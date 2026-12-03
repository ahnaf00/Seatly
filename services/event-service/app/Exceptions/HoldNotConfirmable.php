<?php

declare(strict_types=1);

namespace App\Exceptions;

use Symfony\Component\HttpKernel\Exception\ConflictHttpException;

final class HoldNotConfirmable extends ConflictHttpException
{
    public function __construct(string $message = 'Only a current HELD reservation can be confirmed.')
    {
        parent::__construct($message);
    }
}
