<?php

declare(strict_types=1);

namespace App\Services;

use Illuminate\Support\Facades\Context;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Str;
use Throwable;

final class OutboxRelay
{
    public function __construct(private readonly BookingStream $stream) {}

    public function publishNext(): bool
    {
        $error = null;
        $found = DB::transaction(function () use (&$error): bool {
            $row = DB::table('outbox_events')->whereNull('published_at')
                ->orderBy('attempts')->orderBy('id')->lock('FOR UPDATE SKIP LOCKED')->first();
            if (!$row) {
                return false;
            }

            $changes = ['attempts' => $row->attempts + 1, 'updated_at' => now()];
            try {
                $payload = json_decode($row->payload, true, flags: JSON_THROW_ON_ERROR);
                Context::add('correlation_id', $payload['correlation_id'] ?? (string) Str::uuid());
                $this->stream->publish($payload);
                $changes['published_at'] = now();
            } catch (Throwable $exception) {
                $error = $exception;
            }
            DB::table('outbox_events')->where('id', $row->id)->update($changes);
            return true;
        });

        // Commit the attempt and release the lock before backing off. If the
        // commit itself fails after XADD, the same saved message can be replayed.
        if ($error !== null) {
            throw $error;
        }
        if ($found) {
            Log::info('Booking confirmation published');
        }
        return $found;
    }
}
