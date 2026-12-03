<?php

declare(strict_types=1);

namespace App\Providers;

use Illuminate\Support\ServiceProvider;
use InvalidArgumentException;
use Prometheus\CollectorRegistry;
use Prometheus\Storage\APCng;
use Prometheus\Storage\InMemory;

final class AppServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        $this->app->singleton(CollectorRegistry::class, static fn () => new CollectorRegistry(
            match (config('seatly.metrics_storage')) {
                'apcu' => new APCng(),
                'in_memory' => new InMemory(),
                default => throw new InvalidArgumentException('Unknown metrics storage.'),
            },
            false,
        ));
    }
}
