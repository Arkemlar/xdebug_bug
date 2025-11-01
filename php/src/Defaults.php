<?php declare(strict_types=1);

namespace App;

final class Defaults
{
    public const LOCALE = 'ru_RU';
    public const TIMEZONE = 'Europe/Moscow';
    public const DATETIME_FORMAT = 'Y-m-d H:i:s P'; // "2024-08-25 16:49:37 +03:00"
    public const DATE_FORMAT = 'Y-m-d';
    public const TIME_FORMAT = 'H:i:s P';
    /** @var string Time will be in default {@see self::TIMEZONE} */
    public const TIME_FORMAT_WITHOUT_TIMEZONE = 'H:i:s';

    public const REGEX_KEYBOARD_PRINTABLE = '/^[a-zа-яё0-9~`!?@#$%^&*()_\-+={}\[\]<>|\/\\\\:;"\',.\t\r\n ]*$/iu';
}
