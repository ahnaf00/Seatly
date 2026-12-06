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
            $status === 409, $status === 422 => $error->getMessage(),
            $status === 404 => 'The requested resource could not be found.',
            $status === 503 => $error->getMessage() ?: 'The database is unavailable.',
            default => $title,
        };

        $id = $request->attributes->get('correlation_id') ?? (string) Str::uuid();
        $headers = $error instanceof HttpExceptionInterface ? $error->getHeaders() : [];

        return response()->json([
            'type' => 'about:blank',
            'title' => $title,
            'status' => $status,
            'detail' => $detail,
            'correlation_id' => $id,
        ], $status, array_merge($headers, [
            'Content-Type' => 'application/problem+json',
            'X-Correlation-Id' => $id,
        ]));
    }
}
