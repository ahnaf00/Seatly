<?php

declare(strict_types=1);

namespace App\Enums;

enum EventStatus: string
{
    case Draft = 'DRAFT';
    case OnSale = 'ON_SALE';
    case Closed = 'CLOSED';
}
