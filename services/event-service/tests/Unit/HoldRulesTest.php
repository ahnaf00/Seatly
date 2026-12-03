<?php

declare(strict_types=1);

namespace Tests\Unit;

use App\Enums\HoldStatus;
use App\Enums\SeatAvailability;
use App\Exceptions\HoldNotConfirmable;
use App\Exceptions\SeatUnavailable;
use PHPUnit\Framework\Attributes\DataProvider;
use PHPUnit\Framework\TestCase;

final class HoldRulesTest extends TestCase
{
    public function test_only_current_held_claim_can_be_sold(): void
    {
        self::assertSame(HoldStatus::Sold, HoldStatus::Held->afterConfirmation(false));
        self::assertSame(HoldStatus::Expired, HoldStatus::Held->afterConfirmation(true));

        $this->expectException(HoldNotConfirmable::class);
        HoldStatus::Sold->afterConfirmation(false);
    }

    public function test_release_preserves_terminal_statuses(): void
    {
        self::assertSame(HoldStatus::Released, HoldStatus::Held->afterRelease());
        self::assertSame(HoldStatus::Released, HoldStatus::Released->afterRelease());
        self::assertSame(HoldStatus::Expired, HoldStatus::Expired->afterRelease());

        $this->expectException(SeatUnavailable::class);
        HoldStatus::Sold->afterRelease();
    }

    #[DataProvider('availabilityCases')]
    public function test_availability(?HoldStatus $claim, bool $lapsed, SeatAvailability $expected): void
    {
        self::assertSame($expected, SeatAvailability::forHold($claim, $lapsed));
    }

    public static function availabilityCases(): array
    {
        return [
            [null, false, SeatAvailability::Available],
            [HoldStatus::Held, false, SeatAvailability::Held],
            [HoldStatus::Held, true, SeatAvailability::Available],
            [HoldStatus::Sold, true, SeatAvailability::Sold],
            [HoldStatus::Released, false, SeatAvailability::Available],
            [HoldStatus::Expired, true, SeatAvailability::Available],
        ];
    }
}
