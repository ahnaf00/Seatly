<?php

namespace App\Services;

use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\Client\Response;
use Illuminate\Support\Facades\Http;
use Symfony\Component\HttpKernel\Exception\ServiceUnavailableHttpException;

final class Downstream
{
    public function call(string $service, string $method, string $path, array $body = [], array $headers = []): Response
    {
        $http = Http::baseUrl(config("seatly.$service"))->acceptJson()->withoutRedirecting()
            ->withHeaders(['X-Correlation-Id' => request()->attributes->get('correlation_id')] + $headers)
            ->connectTimeout(config('seatly.connect_timeout'))->timeout(config('seatly.timeout'));
        $retries = min(2, max(0, config('seatly.retries')));
        for ($attempt = 0; ; $attempt++) {
            try {
                $response = $http->send($method, $path, $method === 'GET' ? [] : ['json' => $body]);
                if (!$response->serverError()) {
                    return $response;
                }
            } catch (ConnectionException) {
                // A retry uses the same booking, hold or payment identifier.
            }
            if ($attempt >= $retries) {
                throw new ServiceUnavailableHttpException(null, 'A downstream service is unavailable.');
            }
            usleep(config('seatly.backoff_ms') * 1000 * (1 << $attempt));
        }
    }

    public function release(string $id): Response
    {
        return $this->call('event', 'POST', "/internal/holds/$id/release");
    }

    public function bestEffortRelease(string $id): void
    {
        try {
            $this->release($id);
        } catch (ServiceUnavailableHttpException) {
            // The event service also enforces the hold expiry time.
        }
    }
}
