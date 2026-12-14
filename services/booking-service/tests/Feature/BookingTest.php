<?php

namespace Tests\Feature;

use App\Models\Booking;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Str;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

final class BookingTest extends TestCase
{
    use DatabaseMigrations;

    private string $hold;
    private string $payment;
    private string $url;
    private array $headers;
    private array $calls = [];
    private ?\Closure $reply = null;

    protected function setUp(): void
    {
        parent::setUp();
        $this->assertSame('bookings_test', DB::connection()->getDatabaseName());
        config(['seatly.backoff_ms' => 0]);
        $this->hold = (string) Str::uuid();
        $this->payment = (string) Str::uuid();
        Http::preventStrayRequests();
    }

    private function open(string $outcome = 'APPROVED', array $confirm = [200], int $release = 200, int $chargeCode = 201): void
    {
        Http::fake(function (Request $request) use ($outcome, &$confirm, $release, $chargeCode) {
            $path = parse_url($request->url(), PHP_URL_PATH);
            $this->calls[] = $path;
            $correlation = $request->header('X-Correlation-Id')[0] ?? '';
            $this->assertTrue($correlation === 'booking-test' || (str_ends_with($path, '/release') && Str::isUuid($correlation)));
            $this->assertSame(0, DB::connection()->transactionLevel());
            if ($this->reply && ($response = ($this->reply)($path)) !== null) {
                return $response;
            }
            if ($path === '/internal/holds') {
                $this->assertSame(600, $request['ttl_s']);
                return Http::response([
                    'hold_id' => $this->hold, 'price_minor' => 2400, 'currency' => 'SGD',
                    'expires_at' => now()->addMinutes(10)->toISOString(), 'event_title' => 'Show',
                    'starts_at' => now()->addDay()->toISOString(),
                ], 201);
            }
            if ($path === '/internal/charges') {
                $this->assertTrue($request->hasHeader('Idempotency-Key', 'charge:'.$request['booking_id']));
                return Http::response(['payment_id' => $this->payment, 'booking_id' => $request['booking_id'],
                    'status' => $outcome], $chargeCode);
            }
            if (str_ends_with($path, '/confirm')) {
                $this->assertSame('APPROVED', Booking::sole()->payment_status);
                return Http::response(['status' => 'SOLD'], array_shift($confirm));
            }
            if (str_ends_with($path, '/release')) return Http::response([], $release);
            if (str_ends_with($path, '/void')) return Http::response(['status' => 'VOIDED']);
            return Http::response([], 503);
        });
        $result = $this->postJson(self::BOOKINGS, [
            'event_id' => 1, 'seat_id' => 2, 'amount_minor' => 1,
            'customer' => ['name' => 'Example', 'email' => 'demo@example.test'],
        ], ['X-Correlation-Id' => 'booking-test'])->assertCreated()->assertJsonPath('amount_minor', 2400);
        $access = $result->json('access_token');
        $this->assertMatchesRegularExpression('/^[A-Za-z0-9_-]{43}$/', $access);
        $this->assertSame(hash('sha256', $access), Booking::sole()->access_token_hash);
        $this->assertStringContainsString('no-store', $result->headers->get('Cache-Control'));
        $this->headers = ['Authorization' => 'Bearer '.$access, 'X-Correlation-Id' => 'booking-test',
            'Idempotency-Key' => 'checkout-key'];
        $this->url = self::BOOKINGS.'/'.$result->json('id');
    }

    private function checkout(array $headers = [], string $token = 'tok_ok')
    {
        return $this->postJson($this->url.'/checkout', ['card_token' => $token], $headers + $this->headers);
    }

    public function test_confirmation_replays_and_creates_one_outbox_event(): void
    {
        $this->open();
        $this->checkout()->assertOk()->assertJsonPath('status', 'CONFIRMED');
        $this->checkout()->assertOk();
        $this->checkout(['Idempotency-Key' => 'another-key'])->assertOk();
        $this->checkout(token: 'tok_other')->assertUnprocessable();
        $this->assertDatabaseCount('outbox_events', 1);
        $row = DB::table('outbox_events')->sole();
        $booking = Booking::sole();
        $this->assertEquals([
            'message_id' => $row->message_id, 'type' => 'booking.confirmed', 'schema_version' => 1,
            'booking_id' => $booking->id, 'event_id' => 1, 'seat_id' => 2, 'amount_minor' => 2400,
            'currency' => 'SGD', 'confirmed_at' => $booking->confirmed_at->toISOString(),
            'correlation_id' => 'booking-test',
        ], json_decode($row->payload, true, flags: JSON_THROW_ON_ERROR));
        $this->assertCount(3, $this->calls);
    }

    public static function conflicts(): array
    {
        return [[409, 409, 'CONFIRMED', 200], [409, 200, 'EXPIRED', 409], [404, 200, 'EXPIRED', 409]];
    }

    #[DataProvider('conflicts')]
    public function test_recovers_sold_or_voids_lost_hold(int $confirm, int $release, string $status, int $code): void
    {
        $this->open(confirm: [$confirm], release: $release);
        $this->checkout()->assertStatus($code);
        $this->assertSame($status, Booking::sole()->status);
        $count = count($this->calls);
        $this->checkout()->assertStatus($code);
        $this->assertCount($count, $this->calls);
        $this->assertDatabaseCount('outbox_events', (int) ($status === 'CONFIRMED'));
        if ($status === 'EXPIRED') $this->assertSame('VOIDED', Booking::sole()->payment_status);
    }

    public function test_replayed_decline_is_decided_by_body(): void
    {
        $this->open('DECLINED', chargeCode: 200);
        $this->checkout()->assertStatus(402)->assertJsonPath('status', 'FAILED')
            ->assertJsonPath('booking_id', Booking::sole()->id)->assertHeader('Content-Type', 'application/problem+json');
        $this->assertSame("/internal/holds/{$this->hold}/release", end($this->calls));
        $this->checkout()->assertStatus(402);
        $this->assertCount(3, $this->calls);
    }

    public function test_approved_payment_resumes_after_retry_exhaustion_even_after_hold_expiry(): void
    {
        $this->open(confirm: [500, 500, 500, 200]);
        $this->checkout()->assertServiceUnavailable();
        Booking::sole()->update(['hold_expires_at' => now()->subMinute()]);
        $this->getJson($this->url, $this->headers)->assertJsonPath('status', 'PENDING');
        $this->checkout(['Idempotency-Key' => 'another-key'])->assertConflict();
        $this->checkout()->assertOk();
        $this->assertSame(1, array_count_values($this->calls)['/internal/charges']);
    }

    public function test_reads_require_bearer_and_lazily_expire_unpaid_hold(): void
    {
        $this->open();
        $this->getJson($this->url.'?access_token=ignored')->assertUnauthorized();
        $this->getJson($this->url, ['Authorization' => 'Bearer wrong'])->assertNotFound();
        $this->getJson(self::BOOKINGS.'/'.Str::uuid(), $this->headers)->assertNotFound();
        Booking::sole()->update(['hold_expires_at' => now()->subSecond()]);
        $this->getJson($this->url, $this->headers)->assertOk()->assertJsonPath('status', 'EXPIRED')
            ->assertJsonMissingPath('access_token_hash')->assertJsonMissingPath('access_token');
        $this->checkout()->assertConflict();
        $this->assertCount(2, $this->calls);
    }

    public function test_external_session_lock_rejects_overlapping_checkout(): void
    {
        $this->open();
        config(['database.connections.competitor' => config('database.connections.pgsql')]);
        $other = DB::connection('competitor');
        $other->select('SELECT pg_advisory_lock(hashtextextended(?, 0))', [Booking::sole()->id]);
        try {
            $this->checkout()->assertConflict()->assertHeader('Retry-After', '1');
            $this->assertCount(1, $this->calls);
        } finally {
            DB::purge('competitor');
        }
    }

    public function test_listener_separation_and_readiness(): void
    {
        $this->getJson(self::MANAGEMENT.'/health')->assertOk();
        $this->getJson(self::MANAGEMENT.'/ready')->assertOk();
        $this->get(self::MANAGEMENT.'/metrics')->assertOk()->assertSee('booking_created_total');
        $this->getJson('http://localhost:8080/health')->assertNotFound();
        $this->postJson(self::MANAGEMENT.'/api/bookings')->assertNotFound();
    }

    public function test_readiness_fails_fast_when_the_database_does_not_answer(): void
    {
        $originalDefault = config('database.default');
        $socket = stream_socket_server('tcp://127.0.0.1:0');
        $this->assertIsResource($socket);

        try {
            $address = stream_socket_get_name($socket, false);
            $this->assertIsString($address);
            [, $port] = explode(':', $address);
            config([
                'database.connections.silent' => array_merge(config('database.connections.pgsql'), [
                    'url' => null,
                    'host' => '127.0.0.1',
                    'port' => $port,
                ]),
                'database.default' => 'silent',
            ]);

            $start = hrtime(true);
            $response = $this->getJson(self::MANAGEMENT.'/ready');
            $elapsedSeconds = (hrtime(true) - $start) / 1_000_000_000;

            $response->assertStatus(503);
            $this->assertLessThan(10, $elapsedSeconds);
            $this->getJson(self::MANAGEMENT.'/health')->assertOk();
        } finally {
            config(['database.default' => $originalDefault]);
            DB::purge('silent');
            fclose($socket);
        }
    }

    public function test_pending_voided_payment_releases_before_expiry(): void
    {
        $this->open();
        Booking::sole()->update(['payment_id' => $this->payment, 'payment_status' => 'VOIDED']);
        $this->reply = function () {
            $this->assertSame('PENDING', Booking::sole()->status);
            return null;
        };
        $this->checkout()->assertConflict()->assertJsonPath('status', 'EXPIRED');
        $this->assertSame(['/internal/holds', "/internal/holds/{$this->hold}/release"], $this->calls);
    }

    public function test_payment_timeout_can_resume_with_same_key(): void
    {
        $this->open();
        $this->reply = fn () => throw new \Illuminate\Http\Client\ConnectionException('Timeout');
        $this->checkout()->assertServiceUnavailable();
        $this->assertSame('PENDING', Booking::sole()->status);
        $this->assertNull(Booking::sole()->payment_id);
        $this->assertSame(3, array_count_values($this->calls)['/internal/charges']);
        $this->reply = null;
        $this->checkout()->assertOk()->assertJsonPath('status', 'CONFIRMED');
    }

    public function test_ticket_requires_confirmation_and_maps_worker_responses(): void
    {
        $this->open();
        $path = $this->url.'/ticket';
        $this->getJson($path, $this->headers)->assertConflict();
        $this->assertCount(1, $this->calls);
        $this->checkout()->assertOk();
        $id = Booking::sole()->id;
        $this->reply = fn () => Http::response([], 404);
        $this->getJson($path, $this->headers)->assertAccepted()->assertHeader('Retry-After', '2')
            ->assertExactJson(['booking_id' => $id, 'status' => 'ISSUING']);
        $ticket = ['ticket_ref' => 'T-1', 'qr_svg' => '<svg/>', 'issued_at' => now()->toISOString()];
        $this->reply = fn () => Http::response($ticket + ['internal' => true, 'booking_id' => 'wrong']);
        $this->getJson($path, $this->headers)->assertOk()->assertExactJson($ticket + ['booking_id' => $id]);
        $this->reply = fn () => throw new \Illuminate\Http\Client\ConnectionException('Unreachable');
        $this->getJson($path, $this->headers)->assertServiceUnavailable();
    }

    public function test_sweep_skips_active_checkout_paid_and_unexpired_bookings(): void
    {
        $this->open();
        $fresh = Booking::sole();
        $expired = $fresh->replicate();
        $expired->fill(['id' => (string) Str::uuid(), 'hold_id' => (string) Str::uuid(),
            'hold_expires_at' => now()->subMinute()])->save();
        $approved = $expired->replicate();
        $approved->fill(['id' => (string) Str::uuid(), 'payment_status' => 'APPROVED'])->save();
        $busy = $expired->replicate();
        $busy->fill(['id' => (string) Str::uuid()])->save();
        config(['database.connections.competitor' => config('database.connections.pgsql')]);
        DB::connection('competitor')->select('SELECT pg_advisory_lock(hashtextextended(?, 0))', [$busy->id]);
        try {
            $this->artisan('bookings:expire-pending')->expectsOutput('Expired bookings: 1')->assertSuccessful();
        } finally {
            DB::purge('competitor');
        }
        $this->assertSame('EXPIRED', $expired->fresh()->status);
        foreach ([$approved, $fresh, $busy] as $untouched) {
            $this->assertSame('PENDING', $untouched->fresh()->status);
        }
        $this->assertSame(['/internal/holds', "/internal/holds/{$expired->hold_id}/release"], $this->calls);
    }

    public function test_request_logs_omit_sensitive_inputs(): void
    {
        $stream = fopen('php://memory', 'w+');
        config(['logging.channels.stderr.with.stream' => $stream]);
        Log::forgetChannel('stderr');
        $this->open();
        $this->checkout(token: 'tok_private_test')->assertOk();
        rewind($stream);
        $logs = stream_get_contents($stream);
        $this->assertStringContainsString('Request completed', $logs);
        foreach ([substr($this->headers['Authorization'], 7), 'Authorization', 'tok_private_test', 'demo@example.test', 'Example'] as $sensitive) {
            $this->assertFalse(str_contains($logs, $sensitive), 'Sensitive input appeared in a request log.');
        }
    }

    public function test_validation_leaves_checkout_available_for_a_valid_request(): void
    {
        $this->open();
        $headers = $this->headers;
        unset($headers['Idempotency-Key']);
        $this->postJson($this->url.'/checkout', ['card_token' => 'tok_ok'], $headers)->assertBadRequest();
        $this->checkout(['Idempotency-Key' => 'short'])->assertUnprocessable();
        $this->checkout(token: ' tok_ok ')->assertUnprocessable();
        $this->assertNull(Booking::sole()->checkout_idempotency_key);
        $this->assertCount(1, $this->calls);
    }

    public static function holdErrors(): array
    {
        return [[404], [409], [422]];
    }

    #[DataProvider('holdErrors')]
    public function test_rejected_hold_creates_no_booking(int $code): void
    {
        Http::fake(['*' => Http::response([], $code)]);
        $this->postJson(self::BOOKINGS, ['event_id' => 1, 'seat_id' => 1,
            'customer' => ['name' => 'Example', 'email' => 'demo@example.test']])
            ->assertStatus($code)->assertHeader('Content-Type', 'application/problem+json');
        Http::assertSentCount(1);
        $this->assertDatabaseEmpty('bookings');
    }
}
