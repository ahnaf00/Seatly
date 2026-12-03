<?php

declare(strict_types=1);

return [
    'service_name' => env('SERVICE_NAME', 'event-service'),
    'revision' => env('APP_REVISION', 'dev'),
    'management_port' => (int) env('MANAGEMENT_PORT', 8081),
    'metrics_storage' => env('METRICS_STORAGE', 'apcu'),
    'dev_metrics_spool' => env('DEV_METRICS_SPOOL'),
    'hold_ttl_seconds' => (int) env('HOLD_TTL_SECONDS', 600),
    'hold_ttl_min' => 60,
    'hold_ttl_max' => 1800,
];
