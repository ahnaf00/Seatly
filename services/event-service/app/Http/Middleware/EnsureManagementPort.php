<?php

declare(strict_types=1);

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

final class EnsureManagementPort
{
    public function handle(Request $request, Closure $next, string $listener = 'management'): Response
    {
        // Host and forwarding headers are client input. Use the listening socket.
        $management = (int) $request->server('SERVER_PORT') === config('seatly.management_port');
        abort_unless($management === ($listener === 'management'), 404);

        return $next($request);
    }
}
