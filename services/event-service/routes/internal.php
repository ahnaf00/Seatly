<?php

declare(strict_types=1);

use App\Http\Controllers\Internal\HoldController;
use App\Http\Controllers\Ops\HealthController;
use App\Http\Controllers\Ops\MetricsController;
use Illuminate\Support\Facades\Route;

Route::prefix('internal/holds')->controller(HoldController::class)->group(function (): void {
    Route::post('/', 'store');
    Route::post('{id}/confirm', 'confirm')->whereUuid('id');
    Route::post('{id}/release', 'release')->whereUuid('id');
});

Route::get('health', [HealthController::class, 'live']);
Route::get('ready', [HealthController::class, 'ready']);
Route::get('metrics', MetricsController::class);
