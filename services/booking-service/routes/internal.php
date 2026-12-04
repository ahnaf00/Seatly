<?php

use App\Http\Controllers\Ops\HealthController;
use App\Http\Controllers\Ops\MetricsController;
use App\Http\Controllers\Ops\RelayController;
use Illuminate\Support\Facades\Route;

Route::get('health', [HealthController::class, 'live']);
if (config('seatly.service_name') === 'booking-relay') {
    Route::get('ready', [RelayController::class, 'ready']);
    Route::get('metrics', [RelayController::class, 'metrics']);
    return;
}
Route::get('ready', [HealthController::class, 'ready']);
Route::get('metrics', MetricsController::class);
