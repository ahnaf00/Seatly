<?php

declare(strict_types=1);

namespace App\Services;

use App\Enums\EventStatus;
use App\Enums\HoldStatus;
use App\Exceptions\HoldNotConfirmable;
use App\Exceptions\SeatUnavailable;
use App\Models\Event;
use App\Models\Seat;
use App\Models\SeatHold;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Support\Facades\DB;
use Symfony\Component\HttpKernel\Exception\UnprocessableEntityHttpException;

final class HoldService
{
    public function claim(int $eventId, int $seatId, string $bookingId, int $ttl): SeatHold
    {
        try {
            return DB::transaction(function () use ($eventId, $seatId, $bookingId, $ttl): SeatHold {
                $existing = $this->findReplay($bookingId, $eventId, $seatId);
                if ($existing !== null) {
                    return $existing;
                }

                $event = Event::where('status', EventStatus::OnSale)->sharedLock()->findOrFail($eventId);
                if (!Seat::where('venue_id', $event->venue_id)->whereKey($seatId)->exists()) {
                    throw new UnprocessableEntityHttpException('Choose a seat at the event venue.');
                }

                SeatHold::where('event_id', $eventId)->where('seat_id', $seatId)
                    ->where('status', HoldStatus::Held)->whereRaw('expires_at < statement_timestamp()')
                    ->update(['status' => HoldStatus::Expired]);

                $hold = SeatHold::create([
                    'event_id' => $eventId,
                    'seat_id' => $seatId,
                    'booking_id' => $bookingId,
                    'status' => HoldStatus::Held,
                    'expires_at' => DB::scalar("SELECT clock_timestamp() + make_interval(secs => ?)", [$ttl]),
                ]);

                return $hold->setRelation('event', $event);
            });
        } catch (UniqueConstraintViolationException $error) {
            if ((string) $error->getCode() !== '23505') {
                throw $error;
            }

            // PostgreSQL requires a rollback before we can read the winning claim.
            return $this->findReplay($bookingId, $eventId, $seatId) ?? throw new SeatUnavailable();
        }
    }

    private function findReplay(string $bookingId, int $eventId, int $seatId): ?SeatHold
    {
        $hold = SeatHold::with('event')->where('booking_id', $bookingId)->first();
        if ($hold !== null && ($hold->event_id !== $eventId || $hold->seat_id !== $seatId)) {
            throw new SeatUnavailable('This booking already identifies a different event or seat.');
        }

        return $hold;
    }

    public function confirm(string $id): SeatHold
    {
        $hold = DB::transaction(function () use ($id): SeatHold {
            $hold = SeatHold::lockForUpdate()->findOrFail($id);
            $hold->status = $hold->status->afterConfirmation($hold->expires_at->isPast());
            $hold->save();

            return $hold;
        });

        // Commit the expiry before reporting the conflict.
        if ($hold->status === HoldStatus::Expired) {
            throw new HoldNotConfirmable();
        }

        return $hold;
    }

    public function release(string $id): SeatHold
    {
        return DB::transaction(function () use ($id): SeatHold {
            $hold = SeatHold::lockForUpdate()->findOrFail($id);
            $hold->status = $hold->status->afterRelease();
            if ($hold->isDirty('status')) {
                $hold->save();
            }

            return $hold;
        });
    }
}
