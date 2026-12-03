<?php

declare(strict_types=1);

namespace App\Enums;

enum SeatAvailability: string
{
    case Available = 'AVAILABLE';
    case Held = 'HELD';
    case Sold = 'SOLD';

    public static function forHold(?HoldStatus $status, bool $lapsed): self
    {
        return match ($status) {
            HoldStatus::Sold => self::Sold,
            HoldStatus::Held => $lapsed ? self::Available : self::Held,
            default => self::Available,
        };
    }
}
