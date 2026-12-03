<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

final class Booking extends Model
{
    public $incrementing = false;
    protected $keyType = 'string';
    protected $guarded = [];
    protected $dateFormat = 'Y-m-d H:i:s.u';
    protected $hidden = ['access_token_hash', 'checkout_request_hash', 'checkout_idempotency_key'];
    protected $casts = [
        'hold_expires_at' => 'immutable_datetime',
        'event_starts_at' => 'immutable_datetime',
        'confirmed_at' => 'immutable_datetime',
    ];
}
