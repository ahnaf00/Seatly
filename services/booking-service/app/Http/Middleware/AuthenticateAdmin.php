<?php

declare(strict_types=1);

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * Guards /api/admin/* with the shared ADMIN_API_TOKEN (FR-ADM-01).
 *
 * Fails closed: without a configured token of at least 32 characters every admin request is
 * answered with 503. The presented token is compared in constant time and never logged.
 */
final class AuthenticateAdmin
{
    private const MIN_TOKEN_LENGTH = 32;

    public function handle(Request $request, Closure $next): Response
    {
        $expected = (string) config('seatly.admin_token');
        abort_if(strlen($expected) < self::MIN_TOKEN_LENGTH, 503, 'Admin API is disabled.');

        $presented = preg_match('/\ABearer ([!-~]+)\z/i', (string) $request->header('Authorization', ''), $match) === 1
            ? $match[1]
            : '';
        abort_unless(hash_equals($expected, $presented), 401, '', ['WWW-Authenticate' => 'Bearer']);

        return $next($request);
    }
}
