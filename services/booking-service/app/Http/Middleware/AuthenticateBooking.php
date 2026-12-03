<?php

namespace App\Http\Middleware;

use App\Models\Booking;
use Closure;
use Illuminate\Http\Request;
use Illuminate\Support\Str;
use Symfony\Component\HttpFoundation\Response;

final class AuthenticateBooking
{
    public function handle(Request $request, Closure $next): Response
    {
        abort_unless(preg_match('/\ABearer ([A-Za-z0-9_-]+)\z/i', $request->header('Authorization', ''), $match), 401);
        $id = $request->route('id');
        $booking = Str::isUuid($id) ? Booking::find($id) : null;
        $matches = hash_equals($booking?->access_token_hash ?? str_repeat('0', 64), hash('sha256', $match[1]));
        abort_unless($booking && $matches, 404);
        $request->attributes->set('booking', $booking);

        return $next($request);
    }
}
