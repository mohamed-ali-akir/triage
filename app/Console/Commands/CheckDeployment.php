<?php

namespace App\Console\Commands;

use App\Models\User;
use App\Services\Ai\AiProvider;
use App\Services\Ai\Providers\DemoAiProvider;
use App\Services\Demo\DemoMode;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;

class CheckDeployment extends Command
{
    protected $signature = 'triage:check-deployment';

    protected $description = 'Check that the configuration is safe before the application is opened to real users';

    public function handle(): int
    {
        // Read once: each account costs one bcrypt check.
        $demoAccounts = $this->demoAccounts();

        $checks = [
            ['APP_ENV vaut « production »', app()->isProduction(), 'Renseignez APP_ENV=production dans .env.'],
            ['Le mode débogage est coupé', ! config('app.debug'), 'Renseignez APP_DEBUG=false : une page d\'erreur détaillée révèle la configuration.'],
            ['L\'adresse du site est en HTTPS', Str::startsWith((string) config('app.url'), 'https://'), 'Renseignez APP_URL avec une adresse en https://.'],
            ['Le cookie de session est réservé à HTTPS', (bool) config('session.secure'), 'Renseignez SESSION_SECURE_COOKIE=true.'],
            ['La base de données n\'utilise pas le compte root', config('database.connections.'.config('database.default').'.username') !== 'root', 'Créez un compte de base de données réservé à Triage.'],
            ['Aucun compte de démonstration n\'est resté', $demoAccounts === [], 'Supprimez ou changez le mot de passe de : '.implode(', ', $demoAccounts).'.'],
            ...(DemoMode::enabled() ? $this->publicDemoChecks() : $this->realUsersChecks()),
        ];

        $failures = 0;

        foreach ($checks as [$label, $passed, $advice]) {
            if ($passed) {
                $this->line("  <info>OK</info>      {$label}");

                continue;
            }

            $failures++;
            $this->line("  <error>À FAIRE</error> {$label}");
            $this->line("          {$advice}");
        }

        if ($failures > 0) {
            $this->newLine();
            $this->error("{$failures} point(s) à corriger avant la mise en production.");

            return self::FAILURE;
        }

        $this->newLine();
        $this->info('La configuration est prête pour la production.');

        return self::SUCCESS;
    }

    /**
     * @return list<array{0: string, 1: bool, 2: string}>
     */
    private function realUsersChecks(): array
    {
        return [
            ['La double authentification est imposée au support', (bool) config('security.require_two_factor_for_staff'), 'Renseignez REQUIRE_2FA_FOR_STAFF=true.'],
            // With "log" or "array" nothing is sent: the reset link of a forgotten password never arrives.
            ['Les e-mails partent vraiment', ! in_array(config('mail.default'), ['log', 'array'], true), 'Renseignez MAIL_MAILER (smtp par exemple) : avec « log », le lien de réinitialisation du mot de passe n\'est jamais envoyé.'],
        ];
    }

    /**
     * The public demo (DEMO_MODE) is read-only and sends nothing: two-factor authentication
     * and real e-mails make no sense there. What matters is that nothing leaves it.
     *
     * @return list<array{0: string, 1: bool, 2: string}>
     */
    private function publicDemoChecks(): array
    {
        $ai = $this->aiProviderInUse();

        return [
            ['Démo : aucun e-mail ne part', config('mail.default') === 'array', 'Le mode démo doit forcer MAIL_MAILER=array (DemoMode::lockDown).'],
            ['Démo : l\'IA est simulée', $ai instanceof DemoAiProvider, "Le fournisseur d'IA utilisé est « {$ai->name()} » : le mode démo doit utiliser DemoAiProvider (AiServiceProvider)."],
        ];
    }

    /**
     * The AI provider the application really gets, built by the container from the configuration
     * of this server. Typed by its contract: what it is depends on DEMO_MODE and AI_PROVIDER here,
     * not on the configuration of the machine where the code is analysed.
     */
    private function aiProviderInUse(): AiProvider
    {
        return $this->laravel->make(AiProvider::class);
    }

    /**
     * Demonstration accounts (@triage.test) that still have the well-known password.
     *
     * @return list<string>
     */
    private function demoAccounts(): array
    {
        return User::query()
            ->where('email', 'like', '%@triage.test')
            ->where('is_active', true)
            ->get()
            ->filter(fn (User $user): bool => Hash::check('password', $user->password))
            ->pluck('email')
            ->values()
            ->all();
    }
}
