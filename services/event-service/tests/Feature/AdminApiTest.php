<?php

declare(strict_types=1);

namespace Tests\Feature;

use App\Models\SeatHold;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

final class AdminApiTest extends TestCase
{
    use RefreshDatabase;

    protected bool $seed = true;

    private const ADMIN = 'http://localhost:8080/api/admin';

    private const HOLDS = self::MANAGEMENT.'/internal/holds';

    private const TOKEN = 'admin-token-for-tests-0123456789abcdef0123456789abcdef';

    protected function beforeRefreshingDatabase(): void
    {
        self::assertSame('events_test', DB::scalar('SELECT current_database()'));
    }

    protected function setUp(): void
    {
        parent::setUp();
        config(['seatly.admin_token' => self::TOKEN]);
    }

    private function admin(): self
    {
        return $this->withHeader('Authorization', 'Bearer '.self::TOKEN);
    }

    /** A valid create-event body; an override of null removes that field. */
    private function newEvent(array $overrides = []): array
    {
        return array_filter(array_replace([
            'title' => 'Harbour Strings',
            'starts_at' => now()->addMonth()->format('Y-m-d\TH:i:sP'),
            'price_minor' => 2800,
            'currency' => 'SGD',
            'status' => 'DRAFT',
            'venue_id' => 1,
        ], $overrides), static fn (mixed $value): bool => $value !== null);
    }

    public function test_admin_api_fails_closed_without_a_strong_token(): void
    {
        foreach (['', 'too-short'] as $configured) {
            config(['seatly.admin_token' => $configured]);
            $this->admin()->getJson(self::ADMIN.'/events')->assertServiceUnavailable()
                ->assertHeader('Content-Type', 'application/problem+json')
                ->assertJsonPath('detail', 'Admin API is disabled.');
        }
    }

    public function test_missing_or_wrong_token_is_rejected_without_echoing_it(): void
    {
        $this->getJson(self::ADMIN.'/events')->assertUnauthorized()
            ->assertHeader('WWW-Authenticate', 'Bearer')
            ->assertHeader('Content-Type', 'application/problem+json');

        foreach (['Bearer wrong-token', 'Basic '.self::TOKEN, self::TOKEN, 'Bearer '.self::TOKEN.'x'] as $header) {
            $this->withHeader('Authorization', $header)->getJson(self::ADMIN.'/venues')
                ->assertUnauthorized()->assertDontSee('wrong-token')->assertDontSee(self::TOKEN);
        }
    }

    public function test_admin_routes_are_not_served_on_the_management_port(): void
    {
        $this->admin()->getJson(self::MANAGEMENT.'/api/admin/events')->assertNotFound();
    }

    public function test_events_include_every_status_with_counts_matching_the_public_seat_map(): void
    {
        $sold = $this->postJson(self::HOLDS, ['event_id' => 1, 'seat_id' => 1, 'booking_id' => (string) Str::uuid()])
            ->assertCreated()->json('hold_id');
        $this->postJson(self::HOLDS."/$sold/confirm")->assertOk();
        $this->postJson(self::HOLDS, ['event_id' => 1, 'seat_id' => 2, 'booking_id' => (string) Str::uuid()])
            ->assertCreated();
        $lapsed = $this->postJson(self::HOLDS, ['event_id' => 1, 'seat_id' => 3, 'booking_id' => (string) Str::uuid()])
            ->assertCreated()->json('hold_id');
        SeatHold::whereKey($lapsed)->update(['expires_at' => now()->subSecond()]);

        $events = $this->admin()->getJson(self::ADMIN.'/events')->assertOk()->assertJsonCount(4)
            ->assertJsonPath('0.title', 'Lantern Quartet')
            ->assertJsonPath('0.venue.name', 'Lantern Hall')
            ->assertJsonPath('0.seat_counts', ['total' => 100, 'available' => 98, 'held' => 1, 'sold' => 1])
            ->assertJsonPath('3.status', 'DRAFT')
            ->assertJsonPath('3.seat_counts.available', 100)
            ->json();

        $public = collect($this->getJson(self::CATALOGUE.'/1/seats')->assertOk()->json())->countBy('availability');
        self::assertSame($events[0]['seat_counts']['available'], $public['AVAILABLE']);
        self::assertSame($events[0]['seat_counts']['held'], $public['HELD']);
        self::assertSame($events[0]['seat_counts']['sold'], $public['SOLD']);
    }

    public function test_seat_map_is_available_for_drafts_and_unknown_events_are_not_found(): void
    {
        $this->getJson(self::CATALOGUE.'/4/seats')->assertNotFound();
        $this->admin()->getJson(self::ADMIN.'/events/4/seats')->assertOk()->assertJsonCount(100)
            ->assertJsonPath('0.availability', 'AVAILABLE')->assertDontSee('booking_id');
        $this->admin()->getJson(self::ADMIN.'/events/999/seats')->assertNotFound();
    }

    public function test_venues_list_seat_counts(): void
    {
        $this->admin()->getJson(self::ADMIN.'/venues')->assertOk()->assertJsonCount(2)
            ->assertJsonPath('0.name', 'Copper Pavilion')->assertJsonPath('0.seat_count', 100)
            ->assertJsonPath('1.name', 'Lantern Hall')->assertJsonPath('1.city', 'Glass Quay');
    }

    public function test_create_event_in_an_existing_venue_reuses_its_seats(): void
    {
        $created = $this->admin()->postJson(self::ADMIN.'/events', $this->newEvent(['starts_at' => '2030-01-15T19:30:00+08:00']))
            ->assertCreated()
            ->assertJsonPath('title', 'Harbour Strings')->assertJsonPath('status', 'DRAFT')
            ->assertJsonPath('starts_at', '2030-01-15T11:30:00.000000Z')
            ->assertJsonPath('venue.id', 1)
            ->assertJsonPath('seat_counts', ['total' => 100, 'available' => 100, 'held' => 0, 'sold' => 0]);

        $this->assertDatabaseCount('seats', 200);
        $this->assertDatabaseCount('venues', 2);
        $this->getJson(self::CATALOGUE.'/'.$created->json('id'))->assertNotFound();
        $this->admin()->getJson(self::ADMIN.'/events')->assertJsonCount(5);
    }

    public function test_create_event_with_a_new_venue_generates_its_seats_in_one_transaction(): void
    {
        $created = $this->admin()->postJson(self::ADMIN.'/events', $this->newEvent([
            'status' => 'ON_SALE',
            'venue_id' => null,
            'venue' => ['name' => 'Glass Studio', 'city' => 'Aster Park', 'sections' => [
                ['label' => 'A', 'rows' => 3, 'seats_per_row' => 8],
                ['label' => 'B', 'rows' => 2, 'seats_per_row' => 5],
            ]],
        ]))->assertCreated()
            ->assertJsonPath('venue.name', 'Glass Studio')
            ->assertJsonPath('seat_counts.total', 34);

        $venue = $created->json('venue.id');
        $this->assertDatabaseCount('seats', 234);
        $this->assertDatabaseHas('seats', ['venue_id' => $venue, 'section' => 'A', 'row_label' => '3', 'seat_number' => '8']);
        $this->assertDatabaseHas('seats', ['venue_id' => $venue, 'section' => 'B', 'row_label' => '2', 'seat_number' => '5']);
        $this->assertDatabaseMissing('seats', ['venue_id' => $venue, 'section' => 'A', 'row_label' => '4']);
        $this->assertDatabaseMissing('seats', ['venue_id' => $venue, 'section' => 'B', 'seat_number' => '6']);
        $this->getJson(self::CATALOGUE.'/'.$created->json('id').'/seats')->assertOk()->assertJsonCount(34);
    }

    #[DataProvider('invalidEvents')]
    public function test_invalid_events_are_rejected_without_side_effects(array $overrides): void
    {
        $this->admin()->postJson(self::ADMIN.'/events', $this->newEvent($overrides))->assertUnprocessable()
            ->assertHeader('Content-Type', 'application/problem+json');

        $this->assertDatabaseCount('events', 4);
        $this->assertDatabaseCount('venues', 2);
        $this->assertDatabaseCount('seats', 200);
    }

    public static function invalidEvents(): array
    {
        $venue = fn (array $sections) => ['venue_id' => null, 'venue' => ['name' => 'Hall', 'city' => 'City', 'sections' => $sections]];

        return [
            'empty title' => [['title' => '']],
            'long title' => [['title' => str_repeat('x', 121)]],
            'past start' => [['starts_at' => '2020-01-01T10:00:00Z']],
            'no offset' => [['starts_at' => '2030-01-01T10:00:00']],
            'negative price' => [['price_minor' => -1]],
            'price too high' => [['price_minor' => 100000001]],
            'lowercase currency' => [['currency' => 'sgd']],
            'closed status' => [['status' => 'CLOSED']],
            'unknown venue' => [['venue_id' => 999]],
            'no venue' => [['venue_id' => null]],
            'both venue forms' => [['venue' => ['name' => 'Hall', 'city' => 'City', 'sections' => [['label' => 'A', 'rows' => 1, 'seats_per_row' => 1]]]]],
            'no sections' => [$venue([])],
            'too many seats' => [$venue([['label' => 'A', 'rows' => 26, 'seats_per_row' => 20]])],
            'too many sections' => [$venue(array_map(fn ($i) => ['label' => "S$i", 'rows' => 1, 'seats_per_row' => 1], range(1, 11)))],
            'duplicate labels' => [$venue([['label' => 'A', 'rows' => 1, 'seats_per_row' => 1], ['label' => 'a', 'rows' => 1, 'seats_per_row' => 1]])],
            'zero rows' => [$venue([['label' => 'A', 'rows' => 0, 'seats_per_row' => 1]])],
        ];
    }
}
