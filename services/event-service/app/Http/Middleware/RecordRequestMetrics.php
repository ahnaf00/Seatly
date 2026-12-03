<?php

declare(strict_types=1);

namespace App\Http\Middleware;

use App\Support\Metrics;
use Closure;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Log;
use Symfony\Component\HttpFoundation\Response;

final class RecordRequestMetrics
{
    public function __construct(private readonly Metrics $metrics)
    {
    }

    public function handle(Request $request, Closure $next): Response
    {
        $start = hrtime(true);
        $response = $next($request);

        $method = $request->method();
        $route = $request->route()?->uri() ?? 'unmatched';
        $status = $response->getStatusCode();
        $duration = (hrtime(true) - $start) / 1e9;
        $public = (int) $request->server('SERVER_PORT') !== config('seatly.management_port');

        $this->metrics->observe($method, $route, $status, $duration, $public);
        if ($status === 409 && $route === 'internal/holds') {
            $this->metrics->increment('seat_hold_conflicts_total');
        }
        Log::info('Request completed', compact('method', 'route', 'status'));

        return $response;
    }
}
