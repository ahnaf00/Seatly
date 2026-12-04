<?php

declare(strict_types=1);

namespace App\Console\Commands;

use App\Services\BookingStream;
use App\Services\OutboxRelay;
use App\Support\RelayStatus;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Context;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Str;
use Throwable;

final class RelayOutbox extends Command
{
    protected $signature = 'bookings:relay {--once : Process at most one unpublished confirmation}';
    protected $description = 'Publish committed booking confirmations to Redis Streams';

    public function handle(BookingStream $stream): int
    {
        $relay = new OutboxRelay($stream);
        $once = $this->option('once');
        $stopping = false;
        $this->trap([SIGTERM, SIGINT], function () use (&$stopping) { $stopping = true; });
        $backoff = 1;

        do {
            Context::add('correlation_id', (string) Str::uuid());
            try {
                $found = $relay->publishNext();
                if (!$once) {
                    if (!$found) {
                        $stream->checkConnection();
                    }
                    RelayStatus::record(true);
                }
                $backoff = 1;
                $delay = $found ? 0 : 1;
            } catch (Throwable $error) {
                Log::error('Outbox relay attempt failed', ['exception' => $error]);
                $stream->disconnect();
                if ($once) {
                    return self::FAILURE;
                }
                RelayStatus::record(false);
                $delay = $backoff;
                $backoff = min(8, $backoff * 2);
            }
            if (!$once && !$stopping && $delay > 0) {
                sleep($delay);
            }
        } while (!$once && !$stopping);
        return self::SUCCESS;
    }
}
