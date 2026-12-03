<?php

use App\Http\Controllers\BookingController;
use App\Http\Middleware\AuthenticateBooking;
use Illuminate\Support\Facades\Route;

Route::post('bookings', [BookingController::class, 'store']);
Route::middleware(AuthenticateBooking::class)->prefix('bookings/{id}')->group(function (): void {
    Route::get('/', [BookingController::class, 'show']);
    Route::post('checkout', [BookingController::class, 'checkout'])->name('bookings.checkout');
    Route::get('ticket', [BookingController::class, 'ticket']);
});
