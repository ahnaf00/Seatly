<?php

declare(strict_types=1);

namespace App\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;

final class CreateHoldRequest extends FormRequest
{
    public function rules(): array
    {
        return [
            'event_id' => ['required', 'integer', 'min:1'],
            'seat_id' => ['required', 'integer', 'min:1'],
            'booking_id' => ['required', 'uuid'],
            'ttl_s' => ['integer', 'between:'.config('seatly.hold_ttl_min').','.config('seatly.hold_ttl_max')],
        ];
    }

    protected function prepareForValidation(): void
    {
        $this->mergeIfMissing(['ttl_s' => config('seatly.hold_ttl_seconds')]);
    }
}
