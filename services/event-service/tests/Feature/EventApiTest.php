<?php

declare(strict_types=1);

namespace Tests\Feature;

use App\Enums\HoldStatus;
use App\Models\SeatHold;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

final class EventApiTest extends TestCase
{
    use RefreshDatabase;

    protected bool $seed = true;

    private const HOLDS = self::MANAGEMENT.'/internal/holds';

    protected function beforeRefreshingDatabase(): void
    {
        self::assertSame('events_test', DB::scalar('SELECT current_database()'));
        self::assertSame('in_memory', config('seatly.metrics_storage'));
    }
    private function payload(int $seat = 1): array
    {
        return ['event_id' => 1, 'seat_id' => $seat, 'booking_id' => (string) Str::uuid()];
    }

    public function test_catalogue_lists_only_on_sale_events_in_order_and_loads_the_venue(): void
    {
        $this->getJson(self::CATALOGUE)->assertOk()->assertJsonCount(3)
            ->assertJsonPath('0.title', 'Lantern Quartet')->assertJsonPath('1.title', 'Copper Matinee')
            ->assertJsonPath('2.title', 'Winter Chorus')->assertJsonPath('0.venue.name', 'Lantern Hall');
        $this->getJson(self::CATALOGUE.'/1')->assertOk()->assertJsonPath('venue.city', 'Glass Quay');

        foreach ([4, 999, '9223372036854775808'] as $id) {
            $this->getJson(self::CATALOGUE."/$id")->assertNotFound();
            $this->getJson(self::CATALOGUE."/$id/seats")->assertNotFound();
        }
    }

    public function test_seats_are_projected_in_one_query_without_booking_identity(): void
    {
        $claim = $this->postJson(self::HOLDS, $this->payload())->assertCreated();
        $this->postJson(self::HOLDS, $this->payload(2))->assertCreated();

        $this->postJson(self::HOLDS.'/'.$claim->json('hold_id').'/confirm')->assertOk();
        DB::enableQueryLog();
        DB::flushQueryLog();
        $this->getJson(self::CATALOGUE.'/1/seats')->assertOk()->assertJsonCount(100)
            ->assertJsonPath('0.availability', 'SOLD')->assertJsonPath('1.availability', 'HELD')
            ->assertJsonPath('2.availability', 'AVAILABLE')->assertDontSee('booking_id');
        self::assertCount(1, DB::getQueryLog());
    }

    public function test_claim_uses_authoritative_values_and_replays_even_after_sale(): void
    {
        $payload = $this->payload() + ['currency' => 'USD', 'price_minor' => 1];
        $hold = $this->postJson(self::HOLDS, $payload)->assertCreated()
            ->assertJsonPath('price_minor', 2400)->assertJsonPath('currency', 'SGD')
            ->assertJsonPath('event_title', 'Lantern Quartet')
            ->assertJsonStructure(['hold_id', 'expires_at', 'starts_at'])->json();
        $this->postJson(self::HOLDS, $payload)->assertOk()->assertExactJson($hold);
        $this->postJson(self::HOLDS, array_replace($payload, ['seat_id' => 2]))->assertConflict();
        $url = self::HOLDS.'/'.$hold['hold_id'];
        $this->postJson("$url/confirm")->assertOk()->assertJsonPath('status', 'SOLD');
        $this->postJson("$url/confirm")->assertConflict();
        $this->postJson("$url/release")->assertConflict();
        $this->postJson(self::HOLDS, $payload)->assertOk()->assertExactJson($hold);
        $this->postJson(self::HOLDS, $this->payload())->assertConflict();
        $this->assertDatabaseCount('seat_holds', 1);
    }

    public function test_release_is_idempotent_and_makes_the_seat_claimable(): void
    {
        $id = $this->postJson(self::HOLDS, $this->payload())->assertCreated()->json('hold_id');
        $this->postJson(self::HOLDS, $this->payload())->assertConflict();
        $this->postJson(self::HOLDS."/$id/release")->assertOk()->assertJsonPath('status', 'RELEASED');
        $this->postJson(self::HOLDS."/$id/release")->assertOk()->assertJsonPath('status', 'RELEASED');
        $this->postJson(self::HOLDS."/$id/confirm")->assertConflict();
        $this->postJson(self::HOLDS, $this->payload())->assertCreated();
    }

    public function test_lapsed_hold_is_available_and_replaced_without_a_cleanup_job(): void
    {
        $id = $this->postJson(self::HOLDS, $this->payload())->assertCreated()->json('hold_id');
        SeatHold::whereKey($id)->update(['expires_at' => now()->subSecond()]);
        $this->getJson(self::CATALOGUE.'/1/seats')->assertJsonPath('0.availability', 'AVAILABLE');
        $this->postJson(self::HOLDS, $this->payload())->assertCreated();
        $this->assertDatabaseHas('seat_holds', ['id' => $id, 'status' => 'EXPIRED']);
        $this->postJson(self::HOLDS."/$id/release")->assertOk()->assertJsonPath('status', 'EXPIRED');
        $this->postJson(self::HOLDS."/$id/confirm")->assertConflict();
    }

    public function test_confirmation_commits_expiry_before_returning_conflict(): void
    {
        $id = $this->postJson(self::HOLDS, $this->payload())->assertCreated()->json('hold_id');
        SeatHold::whereKey($id)->update(['expires_at' => now()->subSecond()]);
        $this->postJson(self::HOLDS."/$id/confirm")->assertConflict();
        $this->assertDatabaseHas('seat_holds', ['id' => $id, 'status' => 'EXPIRED']);
    }

    public function test_expiry_command_only_updates_lapsed_held_rows(): void
    {
        $id = $this->postJson(self::HOLDS, $this->payload())->assertCreated()->json('hold_id');
        $this->postJson(self::HOLDS, $this->payload(2))->assertCreated();
        SeatHold::whereKey($id)->update(['expires_at' => now()->subSecond()]);
        $this->artisan('holds:expire')->expectsOutput('Expired 1 hold(s).')->assertSuccessful();
        $this->artisan('holds:expire')->expectsOutput('Expired 0 hold(s).')->assertSuccessful();
    }

    public function test_claim_validation_and_missing_resources(): void
    {
        foreach ([['ttl_s' => 59], ['ttl_s' => 1801], ['booking_id' => 'invalid'], ['seat_id' => 101]] as $bad) {
            $this->postJson(self::HOLDS, array_replace($this->payload(), $bad))->assertUnprocessable();
        }
        foreach ([4, 999] as $id) {
            $this->postJson(self::HOLDS, array_replace($this->payload(), ['event_id' => $id]))->assertNotFound();
        }
        foreach (['confirm', 'release'] as $action) {
            $this->postJson(self::HOLDS.'/'.Str::uuid()."/$action")->assertNotFound();
        }
    }

    #[DataProvider('activeStates')]
    public function test_database_rejects_overlapping_active_rows(HoldStatus $state): void
    {
        $id = $this->postJson(self::HOLDS, $this->payload())->assertCreated()->json('hold_id');
        $copy = SeatHold::findOrFail($id)->replicate();
        $copy->booking_id = (string) Str::uuid();
        $copy->status = $state;
        try {
            DB::transaction(fn () => $copy->save());
            self::fail('Database accepted an overlapping claim.');
        } catch (UniqueConstraintViolationException $error) {
            self::assertSame('23505', (string) $error->getCode());
            self::assertStringContainsString('seat_holds_active_claim', $error->getMessage());
        }
    }

    public static function activeStates(): array
    {
        return [[HoldStatus::Held], [HoldStatus::Sold]];
    }
}
