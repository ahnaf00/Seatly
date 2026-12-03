<?php

namespace App\Http\Controllers;

use App\Models\Booking;
use App\Services\Checkout;
use App\Services\Downstream;
use App\Support\Metrics;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Validator;
use Illuminate\Support\Str;
use Throwable;

final class BookingController
{
    public function __construct(private Downstream $downstream, private Checkout $flow) {}

    public function store(Request $request, Metrics $metrics): JsonResponse
    {
        $body = Validator::make($request->json()->all(), [
            'event_id' => 'required|integer|min:1',
            'seat_id' => 'required|integer|min:1',
            'customer.name' => 'required|string|max:120',
            'customer.email' => 'required|email|max:254',
        ])->validate();
        $id = (string) Str::uuid();
        $response = $this->downstream->call('event', 'POST', '/internal/holds', [
            'booking_id' => $id, 'event_id' => $body['event_id'], 'seat_id' => $body['seat_id'],
            'ttl_s' => config('seatly.hold_ttl_seconds'),
        ]);
        abort_if($response->status() === 409, 409, 'seat taken');
        abort_if($response->status() === 404, 404);
        abort_if($response->status() === 422, 422, 'Invalid seat.');
        abort_unless(in_array($response->status(), [200, 201], true), 503, 'Unable to obtain a hold.');
        $hold = $response->json();
        abort_unless(Str::isUuid($hold['hold_id'] ?? null), 503, 'Unexpected hold response.');
        try {
            $token = rtrim(strtr(base64_encode(random_bytes(32)), '+/', '-_'), '=');
            $booking = Booking::create([
                'id' => $id, 'event_id' => $body['event_id'], 'seat_id' => $body['seat_id'],
                'hold_id' => $hold['hold_id'], 'hold_expires_at' => $hold['expires_at'],
                'event_title' => $hold['event_title'], 'event_starts_at' => $hold['starts_at'],
                'customer_name' => $body['customer']['name'], 'customer_email' => $body['customer']['email'],
                'amount_minor' => $hold['price_minor'], 'currency' => $hold['currency'],
                'access_token_hash' => hash('sha256', $token), 'status' => 'PENDING',
            ]);
        } catch (Throwable $error) {
            $this->downstream->bestEffortRelease($hold['hold_id']);
            throw $error;
        }
        $metrics->created();
        return response()->json($booking->only(['id', 'status', 'hold_expires_at', 'amount_minor',
            'currency', 'event_title', 'event_starts_at']) + ['access_token' => $token], 201)
            ->header('Cache-Control', 'no-store');
    }

    public function show(Request $request): JsonResponse
    {
        return response()->json($this->flow->read($request->attributes->get('booking')));
    }

    public function checkout(Request $request): JsonResponse
    {
        $key = $request->header('Idempotency-Key');
        abort_if($key === null || $key === '', 400, 'Idempotency-Key is required.');
        abort_unless(preg_match('/\A[!-~]{8,255}\z/', $key), 422, 'Invalid Idempotency-Key.');
        $token = $request->json('card_token');
        abort_unless(is_string($token) && preg_match('/\Atok_[a-z0-9_]{1,60}\z/', $token), 422, 'Invalid mock token.');
        $booking = $this->flow->run($request->attributes->get('booking'), $key, $token);
        abort_if($booking->status === 'FAILED', 402, 'Payment declined.');
        abort_if($booking->status === 'EXPIRED', 409, 'Booking expired.');
        return response()->json($booking);
    }

    public function ticket(Request $request): JsonResponse
    {
        $booking = $request->attributes->get('booking');
        abort_unless($booking->status === 'CONFIRMED', 409, 'Booking is not confirmed.');
        $ticket = $this->downstream->call('ticket', 'GET', "/internal/tickets/{$booking->id}");
        if ($ticket->status() === 404) {
            return response()->json(['booking_id' => $booking->id, 'status' => 'ISSUING'], 202)
                ->header('Retry-After', '2');
        }
        abort_unless($ticket->ok(), 503, 'Unable to retrieve ticket.');
        return response()->json([
            'booking_id' => $booking->id,
            'ticket_ref' => $ticket->json('ticket_ref'),
            'qr_svg' => $ticket->json('qr_svg'),
            'issued_at' => $ticket->json('issued_at'),
        ]);
    }
}
