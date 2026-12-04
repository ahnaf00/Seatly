<?php

declare(strict_types=1);

namespace Tests\Feature;

use App\Services\BookingStream;
use App\Services\OutboxRelay;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Mockery;
use RuntimeException;
use Tests\TestCase;

final class OutboxRelayTest extends TestCase
{
    use DatabaseMigrations;

    private function confirmation(): array
    {
        $this->assertSame('bookings_test', DB::connection()->getDatabaseName());
        $id = (string) Str::uuid();
        DB::table('bookings')->insert([
            'id' => $id, 'event_id' => 1, 'seat_id' => 1, 'hold_id' => (string) Str::uuid(),
            'hold_expires_at' => now()->addMinutes(10), 'event_title' => 'Show', 'event_starts_at' => now(),
            'customer_name' => 'Example', 'customer_email' => 'test@example.test',
            'access_token_hash' => hash('sha256', $id), 'amount_minor' => 2400, 'currency' => 'SGD',
            'status' => 'CONFIRMED', 'confirmed_at' => now(),
        ]);
        $payload = [
            'message_id' => (string) Str::uuid(), 'type' => 'booking.confirmed', 'schema_version' => 1,
            'booking_id' => $id, 'event_id' => 1, 'seat_id' => 1, 'amount_minor' => 2400,
            'currency' => 'SGD', 'confirmed_at' => now()->toISOString(), 'correlation_id' => 'relay-test',
        ];
        DB::table('outbox_events')->insert([
            'booking_id' => $id, 'message_id' => $payload['message_id'], 'type' => $payload['type'],
            'schema_version' => 1, 'payload' => json_encode($payload, JSON_THROW_ON_ERROR),
        ]);
        return $payload;
    }

    public function test_empty_once_exits_successfully(): void
    {
        $this->mock(BookingStream::class)->shouldNotReceive('publish');
        $this->artisan('bookings:relay --once')->assertSuccessful();
    }

    public function test_failed_delivery_stays_pending_and_a_retry_uses_the_original_payload(): void
    {
        $payload = $this->confirmation();
        $stream = $this->mock(BookingStream::class);
        $stream->expects('publish')->with(Mockery::on(fn ($p) => $p == $payload))
            ->andThrow(new RuntimeException('Redis unavailable'));
        $stream->expects('disconnect');
        $this->artisan('bookings:relay --once')->assertFailed();
        $this->assertDatabaseHas('outbox_events', ['attempts' => 1, 'published_at' => null]);

        $stream->expects('publish')->with(Mockery::on(fn ($p) => $p == $payload));
        $this->artisan('bookings:relay --once')->assertSuccessful();
        $row = DB::table('outbox_events')->sole();
        $this->assertNotNull($row->published_at);
        $this->assertSame(2, $row->attempts);
        $this->artisan('bookings:relay --once')->assertSuccessful();
    }

    public function test_lost_commit_replays_the_same_event(): void
    {
        $payload = $this->confirmation();
        $stream = $this->mock(BookingStream::class);
        $stream->expects('publish')->twice()->with(Mockery::on(fn ($p) => $p == $payload));
        $relay = new OutboxRelay($stream);
        DB::beginTransaction();
        $this->assertTrue($relay->publishNext());
        DB::rollBack(); // Redis already received the event, but the database commit was lost.
        $this->assertDatabaseHas('outbox_events', ['published_at' => null, 'attempts' => 0]);
        $this->assertTrue($relay->publishNext());
        $this->assertFalse($relay->publishNext());
    }

    public function test_concurrent_relay_skips_the_row_claimed_by_its_peer(): void
    {
        $first = $this->confirmation();
        $second = $this->confirmation();
        config(['database.connections.peer' => config('database.connections.pgsql')]);
        $peerStream = Mockery::mock(BookingStream::class);
        $peerStream->expects('publish')->with(Mockery::on(fn ($p) => $p == $second));
        $stream = $this->mock(BookingStream::class);
        $stream->expects('publish')->with(Mockery::on(fn ($p) => $p == $first))
            ->andReturnUsing(function () use ($peerStream) {
                DB::setDefaultConnection('peer');
                try {
                    DB::statement("SET lock_timeout = '2s'");
                    $this->assertTrue((new OutboxRelay($peerStream))->publishNext());
                } finally {
                    DB::setDefaultConnection('pgsql');
                }
            });
        $this->assertTrue((new OutboxRelay($stream))->publishNext());
        $this->assertSame(2, DB::table('outbox_events')->whereNotNull('published_at')->count());
    }
}
