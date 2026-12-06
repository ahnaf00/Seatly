<?php

declare(strict_types=1);

namespace App\Http\Controllers\Admin;

use App\Enums\EventStatus;
use App\Http\Resources\EventResource;
use App\Http\Resources\SeatAvailabilityResource;
use App\Models\Event;
use App\Models\Seat;
use App\Models\Venue;
use App\Services\SeatAvailabilityService;
use Carbon\CarbonImmutable;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Validator;
use Illuminate\Validation\Rule;
use Illuminate\Validation\Validator as ValidatorInstance;

/**
 * Admin view of the catalogue (FR-ADM-02, FR-ADM-03). Every status is visible here, and seat
 * counts use the same availability rules as the public seat endpoint.
 */
final class AdminEventController
{
    private const MAX_SECTIONS = 10;

    private const MAX_SEATS = 500;

    private const ISO_8601_WITH_OFFSET = '/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d{1,6})?)?(Z|[+-]\d{2}:?\d{2})\z/';

    public function __construct(private readonly SeatAvailabilityService $seats)
    {
    }

    public function index(Request $request): JsonResponse
    {
        $counts = $this->seats->countsByEvent();
        $events = Event::with('venue')->orderBy('starts_at')->orderBy('id')->get();

        return response()->json($events->map(fn (Event $event): array => $this->present($event, $counts, $request))->all());
    }

    public function seats(int $eventId): AnonymousResourceCollection
    {
        return SeatAvailabilityResource::collection($this->seats->forEvent($eventId, anyStatus: true));
    }

    public function store(Request $request): JsonResponse
    {
        $data = Validator::make($request->json()->all(), [
            'title' => ['required', 'string', 'min:1', 'max:120'],
            'starts_at' => ['required', 'string', 'regex:'.self::ISO_8601_WITH_OFFSET, 'date', 'after:now'],
            'price_minor' => ['required', 'integer', 'between:0,100000000'],
            'currency' => ['required', 'string', 'regex:/\A[A-Z]{3}\z/'],
            'status' => ['required', 'string', Rule::in([EventStatus::Draft->value, EventStatus::OnSale->value])],
            'venue_id' => ['required_without:venue', 'prohibits:venue', 'integer', 'min:1', 'exists:venues,id'],
            'venue' => ['required_without:venue_id', 'array:name,city,sections'],
            'venue.name' => ['required_with:venue', 'string', 'min:1', 'max:120'],
            'venue.city' => ['required_with:venue', 'string', 'min:1', 'max:120'],
            'venue.sections' => ['required_with:venue', 'array', 'min:1', 'max:'.self::MAX_SECTIONS],
            'venue.sections.*' => ['array:label,rows,seats_per_row'],
            'venue.sections.*.label' => ['required', 'string', 'min:1', 'max:8', 'distinct:ignore_case'],
            'venue.sections.*.rows' => ['required', 'integer', 'between:1,50'],
            'venue.sections.*.seats_per_row' => ['required', 'integer', 'between:1,100'],
        ])->after(function (ValidatorInstance $validator): void {
            $sections = $validator->getData()['venue']['sections'] ?? null;
            if (!is_array($sections) || $validator->errors()->isNotEmpty()) {
                return;
            }
            $total = array_sum(array_map(
                static fn (array $section): int => (int) $section['rows'] * (int) $section['seats_per_row'],
                $sections,
            ));
            if ($total > self::MAX_SEATS) {
                $validator->errors()->add('venue.sections', 'A new venue can have at most '.self::MAX_SEATS.' seats.');
            }
        })->validate();

        $event = DB::transaction(function () use ($data): Event {
            $venue = isset($data['venue_id'])
                ? Venue::findOrFail($data['venue_id'])
                : $this->createVenue($data['venue']);

            return $venue->events()->create([
                'title' => $data['title'],
                'starts_at' => CarbonImmutable::parse($data['starts_at'])->utc(),
                'price_minor' => $data['price_minor'],
                'currency' => $data['currency'],
                'status' => EventStatus::from($data['status']),
            ]);
        });

        $event->load('venue');

        return response()->json($this->present($event, $this->seats->countsByEvent(), $request), 201);
    }

    /**
     * @param  array{name: string, city: string, sections: list<array{label: string, rows: int, seats_per_row: int}>}  $input
     */
    private function createVenue(array $input): Venue
    {
        $venue = Venue::create(['name' => $input['name'], 'city' => $input['city']]);
        $now = now();
        $seats = [];

        foreach ($input['sections'] as $section) {
            foreach (range(1, (int) $section['rows']) as $row) {
                foreach (range(1, (int) $section['seats_per_row']) as $number) {
                    $seats[] = [
                        'venue_id' => $venue->id,
                        'section' => $section['label'],
                        'row_label' => (string) $row,
                        'seat_number' => (string) $number,
                        'created_at' => $now,
                        'updated_at' => $now,
                    ];
                }
            }
        }

        Seat::insert($seats);

        return $venue;
    }

    /**
     * @param  array<int, array{total: int, available: int, held: int, sold: int}>  $counts
     */
    private function present(Event $event, array $counts, Request $request): array
    {
        return (new EventResource($event))->toArray($request) + [
            'seat_counts' => $counts[$event->id] ?? ['total' => 0, 'available' => 0, 'held' => 0, 'sold' => 0],
        ];
    }
}
