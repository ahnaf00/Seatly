<?php

declare(strict_types=1);

namespace Database\Seeders;

use App\Enums\EventStatus;
use App\Models\Seat;
use App\Models\Venue;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;

final class DatabaseSeeder extends Seeder
{
    public function run(): void
    {
        DB::transaction(function (): void {
            $quay = $this->venue('Lantern Hall', 'Glass Quay');
            $park = $this->venue('Copper Pavilion', 'Aster Park');

            foreach ([
                [$quay, 'Lantern Quartet', '2027-01-08 19:00:00+00', 2400, EventStatus::OnSale],
                [$park, 'Copper Matinee', '2027-01-09 14:00:00+00', 1800, EventStatus::OnSale],
                [$quay, 'Winter Chorus', '2027-01-10 18:00:00+00', 3200, EventStatus::OnSale],
                [$park, 'Spring Rehearsal', '2027-03-12 16:00:00+00', 1500, EventStatus::Draft],
            ] as [$venue, $title, $startsAt, $price, $status]) {
                $venue->events()->updateOrCreate(['title' => $title], [
                    'starts_at' => $startsAt,
                    'price_minor' => $price,
                    'currency' => 'SGD',
                    'status' => $status,
                ]);
            }
        });
    }

    private function venue(string $name, string $city): Venue
    {
        $venue = Venue::firstOrCreate(['name' => $name, 'city' => $city]);
        $seats = [];

        foreach (['A', 'B'] as $section) {
            foreach (range(1, 5) as $row) {
                foreach (range(1, 10) as $number) {
                    $seats[] = [
                        'venue_id' => $venue->id,
                        'section' => $section,
                        'row_label' => (string) $row,
                        'seat_number' => (string) $number,
                        'created_at' => '2026-12-03 00:00:00+00',
                        'updated_at' => '2026-12-03 00:00:00+00',
                    ];
                }
            }
        }

        Seat::insertOrIgnore($seats);

        return $venue;
    }
}
