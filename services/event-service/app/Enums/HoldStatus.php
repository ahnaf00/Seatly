<?php

declare(strict_types=1);

namespace App\Enums;

use App\Exceptions\HoldNotConfirmable;
use App\Exceptions\SeatUnavailable;

enum HoldStatus: string
{
    case Held = 'HELD';
    case Sold = 'SOLD';
    case Released = 'RELEASED';
    case Expired = 'EXPIRED';

    public function afterConfirmation(bool $lapsed): self
    {
        if ($this !== self::Held) {
            throw new HoldNotConfirmable();
        }

        return $lapsed ? self::Expired : self::Sold;
    }

    public function afterRelease(): self
    {
        return match ($this) {
            self::Held, self::Released => self::Released,
            self::Expired => self::Expired,
            self::Sold => throw new SeatUnavailable('A sold seat cannot be released.'),
        };
    }
}
