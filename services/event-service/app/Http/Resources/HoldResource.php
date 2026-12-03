<?php

declare(strict_types=1);

namespace App\Http\Resources;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

final class HoldResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        return [
            'hold_id' => $this->id,
            'expires_at' => $this->expires_at->toISOString(),
            'price_minor' => $this->event->price_minor,
            'currency' => $this->event->currency,
            'event_title' => $this->event->title,
            'starts_at' => $this->event->starts_at->toISOString(),
        ];
    }
}
