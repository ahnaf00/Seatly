<?php

declare(strict_types=1);

return [
    'service_name' => env('SERVICE_NAME', 'booking-service'),
    'revision' => env('APP_REVISION', 'dev'),
    'management_port' => (int) env('MANAGEMENT_PORT', 8081),
    'metrics_storage' => env('METRICS_STORAGE', 'apcu'),
    'dev_metrics_spool' => env('DEV_METRICS_SPOOL'),
    'hold_ttl_seconds' => (int) env('BOOKINGS_HOLD_TTL_SECONDS', 600),
    'event' => env('EVENT_SERVICE_URL', 'http://event-service:8081'),
    'payment' => env('PAYMENT_SERVICE_URL', 'http://payment-service:8081'),
    'ticket' => env('TICKET_WORKER_URL', 'http://ticket-worker:8081'),
    'connect_timeout' => (float) env('DOWNSTREAM_CONNECT_TIMEOUT', 1),
    'timeout' => (float) env('DOWNSTREAM_TIMEOUT', 3),
    'retries' => (int) env('DOWNSTREAM_RETRIES', 2),
    'backoff_ms' => (int) env('DOWNSTREAM_BACKOFF_MS', 200),
    // Shared secret for /api/admin/*. Empty or shorter than 32 characters disables the admin API.
    'admin_token' => (string) env('ADMIN_API_TOKEN', ''),
];
