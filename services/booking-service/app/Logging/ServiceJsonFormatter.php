<?php

declare(strict_types=1);

namespace App\Logging;

use Illuminate\Support\Facades\Context;
use Monolog\Formatter\JsonFormatter;
use Monolog\LogRecord;

final class ServiceJsonFormatter extends JsonFormatter
{
    public function format(LogRecord $record): string
    {
        // Framework exceptions can include SQL bindings and request data.
        $exception = $record->context['exception'] ?? null;
        $context = array_intersect_key($record->context, array_flip(['method', 'route', 'status']));
        if ($exception instanceof \Throwable) {
            $context['exception_type'] = $exception::class;
        }

        return $this->toJson([
            'ts' => $record->datetime->format('Y-m-d\TH:i:s.uP'),
            'level' => strtolower($record->level->getName()),
            'service' => config('seatly.service_name'),
            'env' => config('app.env'),
            'revision' => config('seatly.revision'),
            'correlation_id' => Context::get('correlation_id'),
            'msg' => $exception === null ? $record->message : 'Application exception',
            'context' => (object) $context,
        ])."\n";
    }
}
