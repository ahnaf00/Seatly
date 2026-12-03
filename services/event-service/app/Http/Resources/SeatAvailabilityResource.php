<?php

declare(strict_types=1);

namespace App\Http\Resources;

use App\Enums\HoldStatus;
use App\Enums\SeatAvailability;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

final class SeatAvailabilityResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'section' => $this->section,
            'row_label' => $this->row_label,
            'seat_number' => $this->seat_number,
            'availability' => SeatAvailability::forHold(
                $this->status === null ? null : HoldStatus::from($this->status),
                (bool) $this->lapsed,
            )->value,
        ];
    }
}
