<?php

declare(strict_types=1);

use App\Http\Middleware\AssignCorrelationId;
use App\Http\Middleware\EnsureManagementPort;
use App\Http\Middleware\RecordRequestMetrics;
use App\Support\ProblemDetails;
use Illuminate\Foundation\Application;
use Illuminate\Foundation\Configuration\Exceptions;
use Illuminate\Foundation\Configuration\Middleware;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Route;

return Application::configure(basePath: dirname(__DIR__))
    ->withRouting(
        api: __DIR__.'/../routes/api.php',
        then: static function (): void {
            Route::middleware(EnsureManagementPort::class)->group(base_path('routes/internal.php'));
        },
    )
    ->withMiddleware(static function (Middleware $middleware): void {
        $middleware->trimStrings(except: ['card_token']);
        $middleware->api(prepend: [EnsureManagementPort::class.':public']);
        $middleware->prepend([AssignCorrelationId::class, RecordRequestMetrics::class]);
    })
    ->withExceptions(static function (Exceptions $exceptions): void {
        $exceptions->render(static fn (Throwable $e, Request $request) => ProblemDetails::render($e, $request));
    })
    ->create();
