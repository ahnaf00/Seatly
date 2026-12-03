<?php

declare(strict_types=1);

namespace App\Http\Controllers\Api;

use App\Enums\EventStatus;
use App\Http\Resources\EventResource;
use App\Models\Event;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;

final class EventController
{
    public function index(): AnonymousResourceCollection
    {
        return EventResource::collection(Event::with('venue')->where('status', EventStatus::OnSale)
            ->orderBy('starts_at')->orderBy('id')->get());
    }

    public function show(int $id): EventResource
    {
        return new EventResource(Event::with('venue')->where('status', EventStatus::OnSale)->findOrFail($id));
    }
}
