<?php

declare(strict_types=1);

use App\Http\Controllers\Admin\AdminEventController;
use App\Http\Controllers\Admin\AdminVenueController;
use App\Http\Controllers\Api\EventController;
use App\Http\Controllers\Api\EventSeatController;
use App\Http\Middleware\AuthenticateAdmin;
use Illuminate\Support\Facades\Route;

Route::get('events', [EventController::class, 'index']);
Route::get('events/{eventId}', [EventController::class, 'show'])->whereNumber('eventId');
Route::get('events/{eventId}/seats', EventSeatController::class)->whereNumber('eventId');

// Admin API (FR-ADM-01…03). Public port only, like every route in this file.
Route::middleware(AuthenticateAdmin::class)->prefix('admin')->group(function (): void {
    Route::get('events', [AdminEventController::class, 'index']);
    Route::post('events', [AdminEventController::class, 'store']);
    Route::get('events/{eventId}/seats', [AdminEventController::class, 'seats'])->whereNumber('eventId');
    Route::get('venues', AdminVenueController::class);
});
