<?php

declare(strict_types=1);

namespace Tests;

use Illuminate\Foundation\Testing\TestCase as BaseTestCase;

abstract class TestCase extends BaseTestCase
{
    protected const CATALOGUE = 'http://localhost:8080/api/events';

    protected const MANAGEMENT = 'http://localhost:8081';
}
