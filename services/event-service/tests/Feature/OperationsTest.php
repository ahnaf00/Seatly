<?php

declare(strict_types=1);

namespace Tests\Feature;

use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Route;
use Illuminate\Support\Str;
use RuntimeException;
use Tests\TestCase;

final class OperationsTest extends TestCase
{
    public function test_public_socket_hides_management_routes_even_with_management_host_header(): void
    {
        $this->getJson(self::MANAGEMENT.'/api/events')->assertNotFound();
        $this->withServerVariables(['HTTP_HOST' => 'localhost:8081', 'SERVER_PORT' => 8080]);
        $this->postJson('http://localhost:8080/internal/holds')->assertNotFound();
        foreach (['health', 'ready', 'metrics'] as $path) {
            $this->getJson("http://localhost:8080/$path")->assertNotFound();
        }
    }

    public function test_liveness_survives_database_failure_and_readiness_returns_problem(): void
    {
        config(['database.connections.pgsql.host' => '127.0.0.1', 'database.connections.pgsql.port' => 1]);
        DB::purge('pgsql');
        $this->getJson(self::MANAGEMENT.'/health')->assertOk()->assertJsonPath('status', 'ok');
        $this->getJson(self::MANAGEMENT.'/ready')->assertServiceUnavailable()
            ->assertHeader('Content-Type', 'application/problem+json')->assertDontSee('SQLSTATE');
    }

    public function test_healthy_database_and_prometheus_exposition(): void
    {
        $this->getJson(self::MANAGEMENT.'/ready')->assertOk();
        $body = $this->get(self::MANAGEMENT.'/metrics')->assertOk()->getContent();
        self::assertStringContainsString('http_requests_total{method="GET",route="ready",status="200"} 1', $body);
        foreach (['http_request_duration_seconds_bucket', 'seat_holds_created_total',
            'seat_hold_conflicts_total', 'seat_holds_confirmed_total'] as $metric) {
            self::assertStringContainsString($metric, $body);
        }
    }

    public function test_validation_uses_problem_json_with_the_callers_correlation_id(): void
    {
        $this->post(self::MANAGEMENT.'/internal/holds', [], ['X-Correlation-Id' => 'trace-42'])
            ->assertUnprocessable()->assertHeader('Content-Type', 'application/problem+json')
            ->assertHeader('X-Correlation-Id', 'trace-42')->assertJsonPath('correlation_id', 'trace-42')
            ->assertJsonPath('status', 422)->assertJsonStructure(['type', 'title', 'status', 'detail', 'correlation_id']);
    }

    public function test_unhandled_errors_are_sanitized_and_unknown_routes_get_a_correlation_id(): void
    {
        Route::get('test-failure', fn () => throw new RuntimeException('private detail'));
        foreach (['/test-failure' => 500, '/up' => 404] as $uri => $status) {
            $response = $this->get($uri)->assertStatus($status)->assertHeader('Content-Type', 'application/problem+json')
                ->assertDontSee('private detail')->assertJsonPath('status', $status);
            $id = $response->json('correlation_id');
            self::assertTrue(Str::isUuid($id));
            $response->assertHeader('X-Correlation-Id', $id);
        }
    }
}
