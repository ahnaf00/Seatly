<?php

declare(strict_types=1);

namespace App\Http\Controllers\Api;

use App\Http\Resources\SeatAvailabilityResource;
use App\Services\SeatAvailabilityService;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;

final class EventSeatController
{
    public function __construct(private readonly SeatAvailabilityService $seats)
    {
    }

    public function __invoke(int $id): AnonymousResourceCollection
    {
        return SeatAvailabilityResource::collection($this->seats->forEvent($id));
    }
}
