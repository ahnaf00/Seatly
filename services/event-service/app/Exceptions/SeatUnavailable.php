<?php

declare(strict_types=1);

namespace App\Exceptions;

use Symfony\Component\HttpKernel\Exception\ConflictHttpException;

final class SeatUnavailable extends ConflictHttpException
{
    public function __construct(string $message = 'This seat already has an active claim.')
    {
        parent::__construct($message);
    }
}
