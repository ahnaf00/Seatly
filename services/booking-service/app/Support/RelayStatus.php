<?php

declare(strict_types=1);

namespace App\Support;

final class RelayStatus
{
    // The management listener and the CLI have separate process memory.
    // This file is private to a single relay container.
    private const FILE = '/tmp/seatly-booking-relay-state';

    public static function record(bool $ready): void
    {
        file_put_contents(self::FILE.'.tmp', $ready ? (string) time() : '0');
        rename(self::FILE.'.tmp', self::FILE);
    }

    public static function ready(): bool
    {
        return is_file(self::FILE) && (int) file_get_contents(self::FILE) >= time() - 15;
    }
}
