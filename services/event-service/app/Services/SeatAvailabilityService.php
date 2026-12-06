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
    /**
     * Seats of one event with their claim state. The public API sees ON_SALE events only;
     * the admin API passes $anyStatus to inspect drafts and closed events as well.
     */
    public function forEvent(int $eventId, bool $anyStatus = false): Collection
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
            ->when(!$anyStatus, fn ($query) => $query->where('events.status', EventStatus::OnSale))
            ->orderBy('seats.id')
            ->select('seats.id', 'seats.section', 'seats.row_label', 'seats.seat_number', 'claims.status')
            ->selectRaw('claims.expires_at < statement_timestamp() AS lapsed')
            ->get();

        if ($rows->isEmpty()) {
            throw new NotFoundHttpException();
        }

        return $rows->whereNotNull('id')->values();
    }

    /**
     * Seat counts for every event in one query, using the same rules as SeatAvailability::forHold:
     * SOLD is sold, HELD is held until it lapses, and everything else is available.
     *
     * @return array<int, array{total: int, available: int, held: int, sold: int}>
     */
    public function countsByEvent(): array
    {
        $rows = DB::table('events')
            ->leftJoin('seats', 'seats.venue_id', '=', 'events.venue_id')
            ->leftJoin('seat_holds as claims', function (JoinClause $join): void {
                $join->on('claims.event_id', '=', 'events.id')
                    ->on('claims.seat_id', '=', 'seats.id')
                    ->whereIn('claims.status', [HoldStatus::Held->value, HoldStatus::Sold->value]);
            })
            ->groupBy('events.id')
            ->select('events.id')
            ->selectRaw('count(seats.id) AS total')
            ->selectRaw('count(claims.id) FILTER (WHERE claims.status = ?) AS sold', [HoldStatus::Sold->value])
            ->selectRaw('count(claims.id) FILTER (WHERE claims.status = ? AND claims.expires_at >= statement_timestamp()) AS held',
                [HoldStatus::Held->value])
            ->get();

        $counts = [];
        foreach ($rows as $row) {
            $total = (int) $row->total;
            $sold = (int) $row->sold;
            $held = (int) $row->held;
            $counts[(int) $row->id] = [
                'total' => $total,
                'available' => $total - $sold - $held,
                'held' => $held,
                'sold' => $sold,
            ];
        }

        return $counts;
    }
}
