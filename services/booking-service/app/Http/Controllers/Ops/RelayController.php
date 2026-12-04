<?php

declare(strict_types=1);

namespace App\Http\Controllers\Ops;

use App\Support\RelayStatus;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\DB;
use PDOException;

final class RelayController
{
    public function ready(): JsonResponse
    {
        abort_unless(RelayStatus::ready(), 503, 'Outbox relay unavailable.');
        return response()->json(['status' => 'ready']);
    }

    public function metrics(): Response
    {
        try {
            $stats = DB::selectOne(<<<'SQL'
                SELECT count(*) FILTER (WHERE published_at IS NULL) AS pending,
                       coalesce(extract(epoch FROM now() - min(created_at) FILTER (WHERE published_at IS NULL)), 0) AS age,
                       coalesce(sum(greatest(0, attempts - (published_at IS NOT NULL)::int)), 0) AS failures
                FROM outbox_events
                SQL);
        } catch (PDOException) {
            $stats = (object) ['pending' => 'NaN', 'age' => 'NaN', 'failures' => 'NaN'];
        }
        $body = "# TYPE outbox_pending gauge\noutbox_pending {$stats->pending}\n"
            ."# TYPE outbox_oldest_pending_seconds gauge\noutbox_oldest_pending_seconds {$stats->age}\n"
            ."# TYPE outbox_publish_failures_total counter\noutbox_publish_failures_total {$stats->failures}\n";
        return response($body, 200, ['Content-Type' => 'text/plain; version=0.0.4; charset=utf-8']);
    }
}
