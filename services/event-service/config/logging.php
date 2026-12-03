<?php

declare(strict_types=1);

use App\Logging\ConfigureJsonLogging;
use Monolog\Handler\StreamHandler;

return [
    'default' => env('LOG_CHANNEL', 'stdout'),
    'channels' => [
        'stdout' => [
            'driver' => 'monolog',
            'handler' => StreamHandler::class,
            'with' => ['stream' => 'php://stdout'],
            'tap' => [ConfigureJsonLogging::class],
            'level' => env('LOG_LEVEL', 'info'),
        ],
        'stderr' => [
            'driver' => 'monolog',
            'handler' => StreamHandler::class,
            'with' => ['stream' => 'php://stderr'],
            'tap' => [ConfigureJsonLogging::class],
            'level' => env('LOG_LEVEL', 'info'),
        ],
    ],
];
