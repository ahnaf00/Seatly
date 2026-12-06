<?php

use App\Http\Controllers\AdminBookingController;
use App\Http\Controllers\BookingController;
use App\Http\Middleware\AuthenticateAdmin;
use App\Http\Middleware\AuthenticateBooking;
use Illuminate\Support\Facades\Route;

Route::post('bookings', [BookingController::class, 'store']);
Route::middleware(AuthenticateBooking::class)->prefix('bookings/{id}')->group(function (): void {
    Route::get('/', [BookingController::class, 'show']);
    Route::post('checkout', [BookingController::class, 'checkout'])->name('bookings.checkout');
    Route::get('ticket', [BookingController::class, 'ticket']);
});

// Admin API (FR-ADM-01, FR-ADM-04…06). Public port only, like every route in this file.
Route::middleware(AuthenticateAdmin::class)->prefix('admin/bookings')->controller(AdminBookingController::class)
    ->group(function (): void {
        Route::get('/', 'index');
        Route::get('summary', 'summary');
        Route::get('{id}', 'show');
    });
