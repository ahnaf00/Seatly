<?php

declare(strict_types=1);

use App\Http\Controllers\Api\EventController;
use App\Http\Controllers\Api\EventSeatController;
use Illuminate\Support\Facades\Route;

Route::get('events', [EventController::class, 'index']);
Route::get('events/{eventId}', [EventController::class, 'show'])->whereNumber('eventId');
Route::get('events/{eventId}/seats', EventSeatController::class)->whereNumber('eventId');
