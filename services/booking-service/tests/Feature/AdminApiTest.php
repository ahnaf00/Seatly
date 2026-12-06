<?php

declare(strict_types=1);

namespace Tests\Feature;

use App\Http\Controllers\AdminBookingController;
use App\Models\Booking;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use Tests\TestCase;

final class AdminApiTest extends TestCase
{
    use DatabaseMigrations;

    private const ADMIN = 'http://localhost:8080/api/admin/bookings';

    private const TOKEN = 'admin-token-for-tests-0123456789abcdef0123456789abcdef';

    private const LIST_FIELDS = ['id', 'event_id', 'event_title', 'seat_id', 'amount_minor', 'currency', 'status',
        'payment_status', 'hold_expires_at', 'created_at', 'confirmed_at', 'customer_email_masked'];

    protected function setUp(): void
    {
        parent::setUp();
        $this->assertSame('bookings_test', DB::connection()->getDatabaseName());
        config(['seatly.admin_token' => self::TOKEN]);
        Http::preventStrayRequests();
    }

    private function admin(): self
    {
        return $this->withHeader('Authorization', 'Bearer '.self::TOKEN);
    }

    private function booking(string $status, array $overrides = []): Booking
    {
        static $minute = 0;
        $minute++;

        return Booking::create(array_replace([
            'id' => (string) Str::uuid(),
            'event_id' => 1,
            'seat_id' => $minute,
            'hold_id' => (string) Str::uuid(),
            'hold_expires_at' => now()->addMinutes(10),
            'event_title' => 'Lantern Quartet',
            'event_starts_at' => now()->addMonth(),
            'customer_name' => 'Alex Tan',
            'customer_email' => 'alex.tan@example.test',
            'access_token_hash' => hash('sha256', 'secret-'.$minute),
            'amount_minor' => 2400,
            'currency' => 'SGD',
            'status' => $status,
            'checkout_idempotency_key' => $status === 'PENDING' ? null : 'key-'.Str::uuid(),
            'checkout_request_hash' => $status === 'PENDING' ? null : str_repeat('a', 64),
            'payment_status' => match ($status) {
                'CONFIRMED' => 'APPROVED',
                'FAILED' => 'DECLINED',
                'EXPIRED' => 'VOIDED',
                default => null,
            },
            'confirmed_at' => $status === 'CONFIRMED' ? now() : null,
            'created_at' => now()->subMinutes(100 - $minute),
        ], $overrides));
    }

    public function test_admin_api_fails_closed_without_a_strong_token(): void
    {
        foreach (['', str_repeat('x', 31)] as $configured) {
            config(['seatly.admin_token' => $configured]);
            $this->admin()->getJson(self::ADMIN)->assertServiceUnavailable()
                ->assertHeader('Content-Type', 'application/problem+json')
                ->assertJsonPath('detail', 'Admin API is disabled.');
        }
    }

    public function test_missing_or_wrong_token_is_rejected(): void
    {
        $this->getJson(self::ADMIN.'/summary')->assertUnauthorized()
            ->assertHeader('WWW-Authenticate', 'Bearer')->assertHeader('Content-Type', 'application/problem+json');
        foreach (['Bearer nope', 'Bearer '.strtoupper(self::TOKEN), 'Basic '.self::TOKEN] as $header) {
            $this->withHeader('Authorization', $header)->getJson(self::ADMIN)->assertUnauthorized()->assertDontSee(self::TOKEN);
        }
        // A customer's booking token is not an admin token.
        $this->withHeader('Authorization', 'Bearer '.hash('sha256', 'secret-1'))->getJson(self::ADMIN)->assertUnauthorized();
    }

    public function test_admin_routes_are_not_served_on_the_management_port(): void
    {
        $this->admin()->getJson(self::MANAGEMENT.'/api/admin/bookings')->assertNotFound();
    }

    public function test_list_is_newest_first_masked_and_free_of_secrets(): void
    {
        $older = $this->booking('CONFIRMED');
        $newer = $this->booking('PENDING', ['customer_email' => 'zed@sample.org']);

        $response = $this->admin()->getJson(self::ADMIN)->assertOk()
            ->assertJsonPath('meta', ['page' => 1, 'per_page' => 20, 'total' => 2])
            ->assertJsonPath('data.0.id', $newer->id)
            ->assertJsonPath('data.0.customer_email_masked', 'z***@sample.org')
            ->assertJsonPath('data.1.id', $older->id)
            ->assertJsonPath('data.1.payment_status', 'APPROVED')
            ->assertJsonPath('data.1.customer_email_masked', 'a***@example.test');

        // Exactly the documented fields: no name, raw email, token hash, checkout key or hash.
        foreach ($response->json('data') as $item) {
            self::assertSame(self::LIST_FIELDS, array_keys($item));
        }
        $response->assertDontSee('Alex Tan')->assertDontSee('alex.tan@')->assertDontSee($older->access_token_hash)
            ->assertDontSee($older->checkout_idempotency_key);
    }

    public function test_filters_and_pagination_bounds(): void
    {
        foreach (['CONFIRMED', 'CONFIRMED', 'PENDING', 'FAILED', 'EXPIRED'] as $status) {
            $this->booking($status);
        }
        $this->booking('CONFIRMED', ['event_id' => 2]);

        $this->admin()->getJson(self::ADMIN.'?status=CONFIRMED')->assertOk()->assertJsonPath('meta.total', 3);
        $this->admin()->getJson(self::ADMIN.'?status=CONFIRMED&event_id=2')->assertOk()->assertJsonPath('meta.total', 1)
            ->assertJsonPath('data.0.event_id', 2);
        $this->admin()->getJson(self::ADMIN.'?per_page=2&page=3')->assertOk()->assertJsonCount(2, 'data')
            ->assertJsonPath('meta', ['page' => 3, 'per_page' => 2, 'total' => 6]);
        $this->admin()->getJson(self::ADMIN.'?per_page=2&page=4')->assertOk()->assertJsonCount(0, 'data');

        foreach (['status=SOLD', 'event_id=0', 'event_id=abc', 'page=0', 'per_page=0', 'per_page=101'] as $query) {
            $this->admin()->getJson(self::ADMIN."?$query")->assertUnprocessable()
                ->assertHeader('Content-Type', 'application/problem+json');
        }
    }

    public function test_summary_counts_statuses_and_sums_confirmed_sales_per_currency(): void
    {
        $this->booking('CONFIRMED');
        $this->booking('CONFIRMED', ['amount_minor' => 1800]);
        $this->booking('CONFIRMED', ['currency' => 'USD', 'amount_minor' => 500]);
        $this->booking('FAILED');
        $this->booking('PENDING');

        $this->admin()->getJson(self::ADMIN.'/summary')->assertOk()->assertExactJson([
            'counts' => ['PENDING' => 1, 'CONFIRMED' => 3, 'FAILED' => 1, 'EXPIRED' => 0],
            'confirmed_sales' => [
                ['currency' => 'SGD', 'amount_minor' => 4200],
                ['currency' => 'USD', 'amount_minor' => 500],
            ],
            'total' => 5,
        ]);
    }

    public function test_detail_includes_the_outbox_correlation_id_when_recorded(): void
    {
        $confirmed = $this->booking('CONFIRMED');
        DB::table('outbox_events')->insert([
            'message_id' => (string) Str::uuid(),
            'booking_id' => $confirmed->id,
            'type' => 'booking.confirmed',
            'schema_version' => 1,
            'payload' => json_encode(['booking_id' => $confirmed->id, 'correlation_id' => 'corr-123']),
            'attempts' => 1,
            'published_at' => now(),
        ]);
        $pending = $this->booking('PENDING');

        $this->admin()->getJson(self::ADMIN.'/'.$confirmed->id)->assertOk()
            ->assertJsonPath('id', $confirmed->id)
            ->assertJsonPath('outbox.correlation_id', 'corr-123')
            ->assertJsonPath('outbox.attempts', 1)
            ->assertJsonStructure(['updated_at', 'outbox' => ['published_at']])
            ->assertDontSee('Alex Tan')->assertDontSee('alex.tan@');
        $this->admin()->getJson(self::ADMIN.'/'.$pending->id)->assertOk()->assertJsonPath('outbox', null);
        $this->admin()->getJson(self::ADMIN.'/'.Str::uuid())->assertNotFound();
        $this->admin()->getJson(self::ADMIN.'/not-a-uuid')->assertNotFound();
    }

    public function test_email_masking(): void
    {
        self::assertSame('a***@example.test', AdminBookingController::maskEmail('alex@example.test'));
        self::assertSame('é***@exämple.test', AdminBookingController::maskEmail('éa@exämple.test'));
        self::assertSame('***', AdminBookingController::maskEmail('no-at-sign'));
        self::assertSame('***', AdminBookingController::maskEmail('@example.test'));
    }
}
