<?php

declare(strict_types=1);

namespace App\Http\Controllers\Ops;

use App\Support\Metrics;
use Illuminate\Http\Response;
use Prometheus\RenderTextFormat;

final class MetricsController
{
    public function __construct(private readonly Metrics $metrics)
    {
    }

    public function __invoke(): Response
    {
        return response($this->metrics->exposition(), 200, ['Content-Type' => RenderTextFormat::MIME_TYPE]);
    }
}
