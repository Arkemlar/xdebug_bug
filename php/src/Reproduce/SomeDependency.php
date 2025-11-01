<?php declare(strict_types=1);

namespace App\Reproduce;

final class SomeDependency {
    public function __invoke()
    {
        echo "Hello World!";
    }
}
