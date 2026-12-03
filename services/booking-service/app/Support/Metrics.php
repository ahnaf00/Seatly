<?php

declare(strict_types=1);

namespace App\Support;

use Prometheus\CollectorRegistry;
use Prometheus\RenderTextFormat;

final class Metrics
{
    public function __construct(private readonly CollectorRegistry $registry)
    {
    }

    public function created(): void
    {
        $this->counter('booking_created_total', []);
    }

    public function checkout(string $outcome): void
    {
        $this->counter('booking_checkouts_total', [$outcome]);
    }

    private function counter(string $name, array $labels, int $amount = 1, bool $local = false): void
    {
        if (!$local && $spool = config('seatly.dev_metrics_spool')) {
            file_put_contents($spool, json_encode(['counter', $name, $labels])."\n", FILE_APPEND | LOCK_EX);
            return;
        }
        $created = $name === 'booking_created_total';
        $this->registry->getOrRegisterCounter('', $name,
            $created ? 'New bookings.' : 'Completed checkouts.', $created ? [] : ['outcome']
        )->incBy($amount, $labels);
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
                    $record = json_decode($line, true, flags: JSON_THROW_ON_ERROR);
                    if ($record[0] === 'counter') {
                        $this->counter($record[1], $record[2], local: true);
                    } else {
                        $this->observe(...$record);
                    }
                }
                ftruncate($stream, 0);
            } finally {
                fclose($stream);
            }
        }

        $this->counter('booking_created_total', [], 0, true);
        foreach (['CONFIRMED', 'FAILED', 'EXPIRED'] as $outcome) {
            $this->counter('booking_checkouts_total', [$outcome], 0, true);
        }

        return (new RenderTextFormat())->render($this->registry->getMetricFamilySamples());
    }
}
