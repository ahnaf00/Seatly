<?php

declare(strict_types=1);

namespace App\Support;

use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpKernel\Exception\HttpExceptionInterface;
use Throwable;

final class ProblemDetails
{
    public static function render(Throwable $error, Request $request): JsonResponse
    {
        $status = match (true) {
            $error instanceof ValidationException => 422,
            $error instanceof HttpExceptionInterface => $error->getStatusCode(),
            default => 500,
        };
        $title = Response::$statusTexts[$status] ?? 'Request failed';
        $detail = match (true) {
            $error instanceof ValidationException => implode(' ', array_merge(...array_values($error->errors()))),
            in_array($status, [400, 402, 409, 422], true) => $error->getMessage(),
            $status === 404 => 'The requested resource could not be found.',
            $status === 503 => $error->getMessage() ?: 'The service is unavailable.',
            default => $title,
        };

        $id = $request->attributes->get('correlation_id') ?? (string) Str::uuid();
        $headers = $error instanceof HttpExceptionInterface ? $error->getHeaders() : [];

        $booking = $request->attributes->get('booking');
        $problem = [
            'type' => 'about:blank',
            'title' => $title,
            'status' => $status,
            'detail' => $detail,
            'correlation_id' => $id,
        ];
        if ($booking && $request->routeIs('bookings.checkout') && in_array($status, [402, 409], true)) {
            $problem['booking_id'] = $booking->id;
            $problem['status'] = $booking->status;
        }
        return response()->json($problem, $status, array_merge($headers, [
            'Content-Type' => 'application/problem+json',
            'X-Correlation-Id' => $id,
        ]));
    }
}
