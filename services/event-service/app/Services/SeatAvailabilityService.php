<?php

declare(strict_types=1);

namespace App\Services;

use App\Enums\EventStatus;
use App\Enums\HoldStatus;
use Illuminate\Database\Query\JoinClause;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;
use Symfony\Component\HttpKernel\Exception\NotFoundHttpException;

final class SeatAvailabilityService
{
    public function forEvent(int $eventId): Collection
    {
        // A left join preserves the event even when its venue has no seats.
        $rows = DB::table('events')
            ->leftJoin('seats', 'seats.venue_id', '=', 'events.venue_id')
            ->leftJoin('seat_holds as claims', function (JoinClause $join): void {
                $join->on('claims.event_id', '=', 'events.id')
                    ->on('claims.seat_id', '=', 'seats.id')
                    ->whereIn('claims.status', [HoldStatus::Held->value, HoldStatus::Sold->value]);
            })
            ->where('events.id', $eventId)
            ->where('events.status', EventStatus::OnSale)
            ->orderBy('seats.id')
            ->select('seats.id', 'seats.section', 'seats.row_label', 'seats.seat_number', 'claims.status')
            ->selectRaw('claims.expires_at < statement_timestamp() AS lapsed')
            ->get();

        if ($rows->isEmpty()) {
            throw new NotFoundHttpException();
        }

        return $rows->whereNotNull('id')->values();
    }
}
