<?php

declare(strict_types=1);

namespace App\Console\Commands;

use App\Enums\HoldStatus;
use App\Models\SeatHold;
use Illuminate\Console\Command;

final class ExpireLapsedHolds extends Command
{
    protected $signature = 'holds:expire';

    protected $description = 'Mark lapsed HELD reservations as EXPIRED';

    public function handle(): int
    {
        $count = SeatHold::where('status', HoldStatus::Held)->whereRaw('expires_at < statement_timestamp()')
            ->update(['status' => HoldStatus::Expired]);

        $this->info("Expired {$count} hold(s).");

        return self::SUCCESS;
    }
}
