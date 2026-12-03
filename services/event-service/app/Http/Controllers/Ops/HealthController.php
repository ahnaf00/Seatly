<?php

declare(strict_types=1);

namespace App\Http\Controllers\Ops;

use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\DB;
use PDOException;
use Symfony\Component\HttpKernel\Exception\ServiceUnavailableHttpException;

final class HealthController
{
    public function live(): JsonResponse
    {
        return response()->json(['status' => 'ok']);
    }

    public function ready(): JsonResponse
    {
        try {
            DB::selectOne('SELECT 1');
        } catch (PDOException $error) {
            throw new ServiceUnavailableHttpException(previous: $error);
        }

        return response()->json(['status' => 'ready']);
    }
}
