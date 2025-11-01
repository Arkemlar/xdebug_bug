<?php declare(strict_types=1);

namespace App\Reproduce;

final class SomeServiceClassB
{
    public function __construct(
        private SomeDependency $someDependency,
    )
    {
    }

    public function callSomeDependency(): void
    {
        $this->someDependency->__invoke();
    }
}
