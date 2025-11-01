<?php

declare(strict_types=1);

namespace App\Reproduce;

use Symfony\Component\Console\Command\Command;
use Symfony\Component\Console\Input\InputInterface;
use Symfony\Component\Console\Output\OutputInterface;

class ReproduceCommand extends Command
{
    public function __construct(
        private SomeServiceClassA $someServiceClassA,
    )
    {
        parent::__construct();
    }

    /**
     * {@inheritdoc}
     */
    protected function configure()
    {
        $this
            ->setName('app:reproduce')
            ->setDescription('Hello PhpStorm');
    }

    protected function execute(InputInterface $input, OutputInterface $output): int
    {
        $this->someServiceClassA->doStuff();

        return Command::SUCCESS;
    }
}
