<?php

declare(strict_types=1);

namespace App\Models;

use App\Enums\EventStatus;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

final class Event extends Model
{
    protected $fillable = ['venue_id', 'title', 'starts_at', 'price_minor', 'currency', 'status'];

    protected $dateFormat = 'Y-m-d H:i:s.u';

    protected function casts(): array
    {
        return [
            'starts_at' => 'immutable_datetime',
            'status' => EventStatus::class,
            'price_minor' => 'integer',
        ];
    }

    public function venue(): BelongsTo
    {
        return $this->belongsTo(Venue::class);
    }

    public function holds(): HasMany
    {
        return $this->hasMany(SeatHold::class);
    }
}
