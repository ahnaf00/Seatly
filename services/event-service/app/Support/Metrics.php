<?php

declare(strict_types=1);

namespace App\Support;

use Prometheus\CollectorRegistry;
use Prometheus\RenderTextFormat;

final class Metrics
{
    private const COUNTERS = [
        'seat_holds_created_total' => 'New seat holds created.',
        'seat_hold_conflicts_total' => 'Seat claim requests rejected with a conflict.',
        'seat_holds_confirmed_total' => 'Seat holds changed to SOLD.',
    ];

    public function __construct(private readonly CollectorRegistry $registry)
    {
    }

    public function increment(string $name, int $amount = 1): void
    {
        $this->registry->getOrRegisterCounter('', $name, self::COUNTERS[$name])->incBy($amount);
    }

    public function observe(string $method, string $route, int $status, float $seconds, bool $public = false): void
    {
        $spool = config('seatly.dev_metrics_spool');
        if ($public && $spool) {
            file_put_contents(
                $spool,
                json_encode([$method, $route, $status, $seconds], JSON_THROW_ON_ERROR)."\n",
                FILE_APPEND | LOCK_EX
            );

            return;
        }

        $this->registry->getOrRegisterCounter(
            '',
            'http_requests_total',
            'Completed HTTP requests.',
            ['method', 'route', 'status']
        )->inc([$method, $route, (string) $status]);
        $this->registry->getOrRegisterHistogram(
            '',
            'http_request_duration_seconds',
            'HTTP request latency.',
            ['method', 'route']
        )->observe($seconds, [$method, $route]);
    }

    public function exposition(): string
    {
        // Only the two-process artisan dev server needs to bridge APCu segments.
        if ($spool = config('seatly.dev_metrics_spool')) {
            $stream = fopen($spool, 'c+');
            try {
                flock($stream, LOCK_EX);
                while (($line = fgets($stream)) !== false) {
                    $this->observe(...json_decode($line, true, flags: JSON_THROW_ON_ERROR));
                }
                ftruncate($stream, 0);
            } finally {
                fclose($stream);
            }
        }

        foreach (array_keys(self::COUNTERS) as $name) {
            $this->increment($name, 0);
        }

        return (new RenderTextFormat())->render($this->registry->getMetricFamilySamples());
    }
}
