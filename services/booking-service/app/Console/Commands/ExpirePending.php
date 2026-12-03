<?php

namespace App\Console\Commands;

use App\Models\Booking;
use App\Services\Downstream;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class ExpirePending extends Command
{
    protected $signature = 'bookings:expire-pending';
    protected $description = 'Expire lapsed unpaid bookings and release their holds';

    public function handle(Downstream $downstream): int
    {
        $cursor = null;
        $count = 0;
        request()->attributes->set('correlation_id', (string) Str::uuid());
        do {
            [$cursor, $holds] = DB::transaction(function () use ($cursor) {
                $query = Booking::where('status', 'PENDING')->whereNull('payment_status')
                    ->whereRaw('hold_expires_at < now()');
                if ($cursor !== null) {
                    $query->where('id', '>', $cursor);
                }
                $rows = $query->orderBy('id')->limit(100)->lock('FOR UPDATE SKIP LOCKED')->get();
                $holds = [];
                foreach ($rows as $booking) {
                    if (DB::scalar('SELECT pg_try_advisory_xact_lock(hashtextextended(?, 0))', [$booking->id])) {
                        $booking->update(['status' => 'EXPIRED']);
                        $holds[] = $booking->hold_id;
                    }
                }
                // Advance past busy rows as well. A later sweep can revisit them.
                return [$rows->count() === 100 ? $rows->last()->id : null, $holds];
            });
            foreach ($holds as $hold) {
                $downstream->bestEffortRelease($hold);
            }
            $count += count($holds);
        } while ($cursor !== null);

        $this->info("Expired bookings: $count");
        return self::SUCCESS;
    }
}
