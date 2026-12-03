<?php

declare(strict_types=1);

namespace App\Http\Controllers\Internal;

use App\Http\Requests\CreateHoldRequest;
use App\Http\Resources\HoldResource;
use App\Services\HoldService;
use App\Support\Metrics;
use Illuminate\Http\JsonResponse;

final class HoldController
{
    public function __construct(private readonly HoldService $holds, private readonly Metrics $metrics)
    {
    }

    public function store(CreateHoldRequest $request): JsonResponse
    {
        $hold = $this->holds->claim(
            $request->integer('event_id'),
            $request->integer('seat_id'),
            $request->validated('booking_id'),
            $request->integer('ttl_s'),
        );

        if ($hold->wasRecentlyCreated) {
            $this->metrics->increment('seat_holds_created_total');
        }

        return (new HoldResource($hold))->response()->setStatusCode($hold->wasRecentlyCreated ? 201 : 200);
    }

    public function confirm(string $id): JsonResponse
    {
        $hold = $this->holds->confirm($id);
        $this->metrics->increment('seat_holds_confirmed_total');

        return response()->json(['hold_id' => $hold->id, 'status' => $hold->status]);
    }

    public function release(string $id): JsonResponse
    {
        $hold = $this->holds->release($id);

        return response()->json(['hold_id' => $hold->id, 'status' => $hold->status]);
    }
}
