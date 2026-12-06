<?php

declare(strict_types=1);

namespace App\Http\Controllers;

use App\Models\Booking;
use Carbon\CarbonImmutable;
use DateTimeInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Validator;
use Illuminate\Support\Str;
use JsonException;

/**
 * Read-only admin view of bookings (FR-ADM-04…06).
 *
 * Customer identity never leaves this controller: the name, the raw email, the access-token hash
 * and the checkout key and hash are not selected, and the email is masked.
 */
final class AdminBookingController
{
    private const STATUSES = ['PENDING', 'CONFIRMED', 'FAILED', 'EXPIRED'];

    private const COLUMNS = ['id', 'event_id', 'event_title', 'seat_id', 'amount_minor', 'currency', 'status',
        'payment_status', 'hold_expires_at', 'created_at', 'updated_at', 'confirmed_at', 'customer_email'];

    public function index(Request $request): JsonResponse
    {
        $query = Validator::make($request->query(), [
            'status' => 'sometimes|string|in:'.implode(',', self::STATUSES),
            'event_id' => 'sometimes|integer|min:1',
            'page' => 'sometimes|integer|min:1|max:100000',
            'per_page' => 'sometimes|integer|min:1|max:100',
        ])->validate();
        $page = (int) ($query['page'] ?? 1);
        $perPage = (int) ($query['per_page'] ?? 20);

        $bookings = Booking::query()
            ->when(isset($query['status']), fn ($builder) => $builder->where('status', $query['status']))
            ->when(isset($query['event_id']), fn ($builder) => $builder->where('event_id', (int) $query['event_id']));
        $total = (clone $bookings)->count();
        $rows = $bookings->orderByDesc('created_at')->orderByDesc('id')
            ->forPage($page, $perPage)->get(self::COLUMNS);

        return response()->json([
            'data' => $rows->map(fn (Booking $booking): array => $this->present($booking))->all(),
            'meta' => ['page' => $page, 'per_page' => $perPage, 'total' => $total],
        ]);
    }

    public function summary(): JsonResponse
    {
        $counts = array_fill_keys(self::STATUSES, 0);
        foreach (DB::table('bookings')->select('status')->selectRaw('count(*) AS total')->groupBy('status')->get() as $row) {
            $counts[$row->status] = (int) $row->total;
        }

        // Money stays in integer minor units, one total per currency (DR-DATA-02).
        $sales = DB::table('bookings')->where('status', 'CONFIRMED')
            ->select('currency')->selectRaw('sum(amount_minor) AS amount_minor')
            ->groupBy('currency')->orderBy('currency')->get()
            ->map(static fn (object $row): array => ['currency' => $row->currency, 'amount_minor' => (int) $row->amount_minor]);

        return response()->json([
            'counts' => $counts,
            'confirmed_sales' => $sales->all(),
            'total' => array_sum($counts),
        ]);
    }

    public function show(string $id): JsonResponse
    {
        abort_unless(Str::isUuid($id), 404);
        $booking = Booking::query()->whereKey($id)->first(self::COLUMNS);
        abort_unless($booking !== null, 404);

        $outbox = DB::table('outbox_events')->where('booking_id', $booking->id)->where('type', 'booking.confirmed')
            ->first(['payload', 'attempts', 'published_at']);

        return response()->json($this->present($booking) + [
            'updated_at' => $this->iso($booking->updated_at),
            'outbox' => $outbox === null ? null : [
                'published_at' => $outbox->published_at === null ? null : $this->iso(CarbonImmutable::parse($outbox->published_at)),
                'attempts' => (int) $outbox->attempts,
                'correlation_id' => $this->correlationId($outbox->payload),
            ],
        ]);
    }

    private function present(Booking $booking): array
    {
        return [
            'id' => $booking->id,
            'event_id' => (int) $booking->event_id,
            'event_title' => $booking->event_title,
            'seat_id' => (int) $booking->seat_id,
            'amount_minor' => (int) $booking->amount_minor,
            'currency' => $booking->currency,
            'status' => $booking->status,
            'payment_status' => $booking->payment_status,
            'hold_expires_at' => $this->iso($booking->hold_expires_at),
            'created_at' => $this->iso($booking->created_at),
            'confirmed_at' => $this->iso($booking->confirmed_at),
            'customer_email_masked' => self::maskEmail((string) $booking->customer_email),
        ];
    }

    /** First character of the local part, then ***, then the domain: a***@example.test. */
    public static function maskEmail(string $email): string
    {
        $at = strrpos($email, '@');
        if ($at === false || $at === 0) {
            return '***';
        }

        return mb_substr($email, 0, 1).'***'.substr($email, $at);
    }

    private function correlationId(string $payload): ?string
    {
        try {
            $value = json_decode($payload, true, flags: JSON_THROW_ON_ERROR)['correlation_id'] ?? null;
        } catch (JsonException) {
            return null;
        }

        return is_string($value) && $value !== '' ? $value : null;
    }

    private function iso(?DateTimeInterface $value): ?string
    {
        return $value === null ? null : CarbonImmutable::instance($value)->utc()->toISOString();
    }
}
