<?php

namespace App\Services;

use App\Models\Booking;
use App\Support\Metrics;
use Closure;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

final class Checkout
{
    public function __construct(private Downstream $downstream, private Metrics $metrics) {}

    private function locked(Booking $booking, Closure $work, bool $waitForCheckout = false): Booking
    {
        $id = [$booking->id];
        if (!DB::scalar('SELECT pg_try_advisory_lock(hashtextextended(?, 0))', $id)) {
            if ($waitForCheckout) {
                abort(409, 'checkout in progress', ['Retry-After' => '1']);
            }
            return $booking->refresh();
        }

        try {
            return $work($booking->refresh());
        } finally {
            DB::select('SELECT pg_advisory_unlock(hashtextextended(?, 0))', $id);
        }
    }

    public function read(Booking $booking): Booking
    {
        if (!$this->lapsed($booking)) {
            return $booking;
        }
        return $this->locked($booking, fn (Booking $fresh) => $this->expireIfNeeded($fresh));
    }

    private function lapsed(Booking $booking): bool
    {
        return $booking->status === 'PENDING' && $booking->payment_status === null && $booking->hold_expires_at->isPast();
    }

    private function expireIfNeeded(Booking $booking): Booking
    {
        if ($this->lapsed($booking)) {
            $booking->update(['status' => 'EXPIRED']);
            $this->downstream->bestEffortRelease($booking->hold_id);
        }
        return $booking;
    }

    public function run(Booking $booking, string $key, string $token): Booking
    {
        $hash = hash('sha256', json_encode(['card_token' => $token], JSON_THROW_ON_ERROR));

        return $this->locked($booking, function (Booking $booking) use ($key, $hash, $token) {
            if ($booking->checkout_idempotency_key === null) {
                try {
                    $booking->update(['checkout_idempotency_key' => $key, 'checkout_request_hash' => $hash]);
                } catch (UniqueConstraintViolationException) {
                    abort(409, 'Idempotency key is already in use.');
                }
            } elseif ($booking->checkout_idempotency_key === $key) {
                abort_unless(hash_equals($booking->checkout_request_hash, $hash), 422, 'Checkout details differ from the original request.');
            } elseif ($booking->status === 'PENDING') {
                abort(409, 'A different checkout key is already in use.');
            }

            $this->expireIfNeeded($booking);
            if ($booking->status !== 'PENDING') {
                return $booking;
            }
            if ($booking->payment_status === null) {
                $charge = $this->downstream->call('payment', 'POST', '/internal/charges', [
                    'booking_id' => $booking->id,
                    'amount_minor' => $booking->amount_minor,
                    'currency' => $booking->currency,
                    'card_token' => $token,
                ], ['Idempotency-Key' => 'charge:'.$booking->id]);
                abort_if($charge->status() === 422, 422, 'Payment request conflicts with the stored charge.');
                $payment = $charge->json();
                abort_unless(in_array($charge->status(), [200, 201, 402], true)
                    && ($payment['booking_id'] ?? null) === $booking->id
                    && Str::isUuid($payment['payment_id'] ?? null)
                    && in_array($payment['status'] ?? null, ['APPROVED', 'DECLINED', 'VOIDED'], true),
                    503, 'Unexpected payment response.');
                $booking->update(['payment_id' => $payment['payment_id'], 'payment_status' => $payment['status']]);
            }

            if ($booking->payment_status === 'DECLINED') {
                $this->downstream->bestEffortRelease($booking->hold_id);
                $booking->update(['status' => 'FAILED']);
            } elseif ($booking->payment_status === 'VOIDED') {
                $this->downstream->bestEffortRelease($booking->hold_id);
                $booking->update(['status' => 'EXPIRED']);
            } else {
                $this->settleApproval($booking);
            }
            $this->metrics->checkout($booking->status);
            return $booking;
        }, true);
    }

    private function settleApproval(Booking $booking): void
    {
        $confirm = $this->downstream->call('event', 'POST', "/internal/holds/{$booking->hold_id}/confirm");
        if ($confirm->ok()) {
            abort_unless($confirm->json('status') === 'SOLD', 503, 'Unexpected confirmation response.');
            $this->confirm($booking);
            return;
        }
        if ($confirm->status() === 409) {
            $release = $this->downstream->release($booking->hold_id);
            if ($release->status() === 409) {
                $this->confirm($booking);
                return;
            }
            abort_unless(in_array($release->status(), [200, 404], true), 503, 'Unable to determine hold status.');
        } else {
            abort_unless($confirm->status() === 404, 503, 'Unexpected confirmation response.');
        }

        $void = $this->downstream->call('payment', 'POST', "/internal/charges/{$booking->payment_id}/void");
        abort_unless($void->ok() && $void->json('status') === 'VOIDED', 503, 'Unable to verify payment void.');
        $booking->update(['payment_status' => 'VOIDED', 'status' => 'EXPIRED']);
    }

    private function confirm(Booking $booking): void
    {
        DB::transaction(function () use ($booking) {
            $booking->update(['status' => 'CONFIRMED', 'confirmed_at' => now()]);
            $message = (string) Str::uuid();
            DB::table('outbox_events')->insert([
                'booking_id' => $booking->id,
                'message_id' => $message,
                'type' => 'booking.confirmed',
                'schema_version' => 1,
                'payload' => json_encode([
                    'message_id' => $message,
                    'type' => 'booking.confirmed',
                    'schema_version' => 1,
                    'booking_id' => $booking->id,
                    'event_id' => $booking->event_id,
                    'seat_id' => $booking->seat_id,
                    'amount_minor' => $booking->amount_minor,
                    'currency' => $booking->currency,
                    'confirmed_at' => $booking->confirmed_at->toISOString(),
                    'correlation_id' => request()->attributes->get('correlation_id'),
                ], JSON_THROW_ON_ERROR),
            ]);
        });
    }
}
