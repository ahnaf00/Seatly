<?php

return [
    'redis_host' => env('REDIS_HOST', 'redis'),
    'redis_port' => (int) env('REDIS_PORT', 6379),
    'redis_username' => env('REDIS_USERNAME', 'booking_producer'),
    'redis_password' => env('REDIS_PASSWORD'),
    'stream' => env('STREAM', 'seatly:booking.confirmed'),
];
