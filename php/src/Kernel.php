<?php declare(strict_types=1);

namespace App;

use CompileError;
use Symfony\Bundle\FrameworkBundle\Kernel\MicroKernelTrait;
use Symfony\Component\DependencyInjection\ContainerBuilder;
use Symfony\Component\ErrorHandler\ErrorHandler;
use Symfony\Component\HttpKernel\Kernel as BaseKernel;

class Kernel extends BaseKernel
{
    use MicroKernelTrait;

    public function getBuildDir(): string
    {
        return $this->getProjectDir().'/var/build/'.$this->environment;
    }

    public function boot(): void
    {
        if (8 !== PHP_INT_SIZE) {
            throw new CompileError('Unsupported platform: Application requires 64 bit system to support 8 bit integer');
        }
        parent::boot();
        ErrorHandler::register(null, false)->setLoggers([
            \E_DEPRECATED => [null],
            \E_USER_DEPRECATED => [null],
        ]);
        date_default_timezone_set($this->getContainer()->getParameter('default_timezone'));
        locale_set_default($this->getContainer()->getParameter('default_locale'));
    }

}
