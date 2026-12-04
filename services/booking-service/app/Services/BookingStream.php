<?php

declare(strict_types=1);

namespace App\Services;

use Illuminate\Support\Facades\Http;
use Predis\Client;
use RuntimeException;

class BookingStream
{
    private readonly Client $client;

    public function __construct()
    {
        $this->client = new Client([
            'host' => config('relay.redis_host'),
            'port' => config('relay.redis_port'),
            'username' => config('relay.redis_username'),
            'password' => config('relay.redis_password'),
            'client_info' => false,
            'timeout' => 1,
            'read_write_timeout' => 2,
        ]);
    }

    public function checkConnection(): void
    {
        $newConnection = !$this->client->isConnected();
        if ($this->client->executeRaw(['PING']) !== 'PONG') {
            throw new RuntimeException('Producer connection unavailable');
        }
        // Pin this authenticated socket before checking the group. A fresh group
        // starts at the stream tail and would skip messages published too soon.
        if ($newConnection) {
            $response = Http::acceptJson()->withoutRedirecting()->connectTimeout(1)->timeout(2)
                ->get(rtrim(config('seatly.ticket'), '/').'/ready');
            if (!$response->ok() || $response->json('status') !== 'ready') {
                throw new RuntimeException('Ticket consumer group unavailable');
            }
        }
    }

    public function disconnect(): void
    {
        $this->client->disconnect();
    }

    public function publish(array $payload): void
    {
        $this->checkConnection();
        $command = ['XADD', config('relay.stream'), 'MAXLEN', '~', '10000', '*'];
        foreach ($payload as $field => $value) {
            $command[] = $field;
            $command[] = (string) $value;
        }
        // Raw commands use the checked socket without a transparent client retry.
        $id = $this->client->executeRaw($command, $error);
        if ($error || !is_string($id) || !preg_match('/^\d+-\d+$/D', $id)) {
            throw new RuntimeException('Redis did not acknowledge the confirmation');
        }
    }
}
