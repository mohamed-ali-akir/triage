<?php

namespace App\Console\Commands;

use App\Services\Demo\DemoDatabase;
use App\Services\Demo\DemoMode;
use Illuminate\Console\Command;

class ResetDemo extends Command
{
    protected $signature = 'triage:demo-reset';

    protected $description = 'Erase the database of the public demo and fill it again with fictional data';

    public function handle(): int
    {
        // The whole database is erased: refused anywhere but on the database of a demo.
        if (! DemoMode::enabled()) {
            $this->error('Refusé : DEMO_MODE n\'est pas activé. Cette commande efface toute la base de données.');

            return self::FAILURE;
        }

        // Second lock, independent of DEMO_MODE: this must be the database of the demo.
        $refusal = DemoDatabase::refusal();

        if ($refusal !== null) {
            $this->error('Refusé, rien n\'a été effacé : '.$refusal);

            return self::FAILURE;
        }

        // Tables rebuilt from the migrations, then reference and demo data (DemoSeeder).
        // Visitors are logged out: the sessions are in the database too.
        $this->call('migrate:fresh', ['--force' => true]);
        $this->call('db:seed', ['--force' => true]);

        $this->info('Démo remise à zéro : données fictives rechargées.');

        return self::SUCCESS;
    }
}
