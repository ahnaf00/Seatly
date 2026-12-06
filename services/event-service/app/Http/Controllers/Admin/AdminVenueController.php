<?php

declare(strict_types=1);

namespace App\Http\Controllers\Admin;

use App\Models\Venue;
use Illuminate\Http\JsonResponse;

/**
 * Venues for the admin create-event form (FR-ADM-03).
 */
final class AdminVenueController
{
    public function __invoke(): JsonResponse
    {
        $venues = Venue::withCount('seats')->orderBy('name')->orderBy('id')->get()
            ->map(static fn (Venue $venue): array => [
                'id' => $venue->id,
                'name' => $venue->name,
                'city' => $venue->city,
                'seat_count' => (int) $venue->seats_count,
            ]);

        return response()->json($venues->all());
    }
}
