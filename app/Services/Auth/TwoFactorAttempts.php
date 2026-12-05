<?php

namespace App\Services\Auth;

use App\Models\User;
use App\Support\Audit;
use Illuminate\Support\Facades\RateLimiter;

/**
 * Wrong two-factor codes, counted per account on the website and the mobile API together.
 *
 * The per-minute limits slow down one burst, not a patient attacker who knows the password:
 * a code of six digits tried thousands of times a day ends up being found. After a few wrong
 * codes the second factor is locked for a day; a right code starts the count again.
 */
class TwoFactorAttempts
{
    public const MESSAGE = 'Trop de codes de double authentification refusés : la connexion à ce compte est bloquée pour 24 heures au plus. Prévenez un administrateur si ce n\'est pas vous.';

    private const DECAY_SECONDS = 24 * 60 * 60;

    public function blocked(User $user): bool
    {
        return RateLimiter::tooManyAttempts($this->key($user), $this->maxFailures());
    }

    /**
     * @param  string  $channel  "web" or "api", written to the security journal
     */
    public function failed(User $user, string $channel): void
    {
        $failures = RateLimiter::hit($this->key($user), self::DECAY_SECONDS);

        if ($failures === $this->maxFailures()) {
            Audit::record('two-factor.locked', ['account' => $user->id, 'channel' => $channel]);
        }
    }

    public function passed(User $user): void
    {
        RateLimiter::clear($this->key($user));
    }

    private function key(User $user): string
    {
        return 'two-factor-failures|'.$user->id;
    }

    private function maxFailures(): int
    {
        return (int) config('security.limits.two_factor_failures_per_day');
    }
}
