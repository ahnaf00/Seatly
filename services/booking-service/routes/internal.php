<?php

use App\Http\Controllers\Ops\HealthController;
use App\Http\Controllers\Ops\MetricsController;
use Illuminate\Support\Facades\Route;

Route::get('health', [HealthController::class, 'live']);
Route::get('ready', [HealthController::class, 'ready']);
Route::get('metrics', MetricsController::class);
