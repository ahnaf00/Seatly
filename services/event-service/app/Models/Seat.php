<?php

declare(strict_types=1);

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

final class Seat extends Model
{
    protected $fillable = ['venue_id', 'section', 'row_label', 'seat_number'];

    protected $dateFormat = 'Y-m-d H:i:s.u';

    public function venue(): BelongsTo
    {
        return $this->belongsTo(Venue::class);
    }

    public function holds(): HasMany
    {
        return $this->hasMany(SeatHold::class);
    }
}
