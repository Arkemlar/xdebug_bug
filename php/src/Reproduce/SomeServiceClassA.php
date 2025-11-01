<?php declare(strict_types=1);

namespace App\Reproduce;

use Symfony\Component\DependencyInjection\Attribute\Lazy;

final class SomeServiceClassA {

    public function __construct(
        //private SomeServiceClassB $someServiceClassB,
        #[Lazy] private SomeServiceClassB $someServiceClassB,
    ) {
    }

    public function doStuff(): void
    {
        $this->someServiceClassB->callSomeDependency();
    }
}
