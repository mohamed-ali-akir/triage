<?php

namespace App\Providers;

use App\Actions\Fortify\ResetUserPassword;
use App\Actions\Fortify\UpdateUserPassword;
use App\Http\Responses\PasswordResetLinkRequested;
use App\Models\User;
use App\Services\Auth\CredentialChecker;
use App\Services\Auth\TwoFactorAttempts;
use App\Support\Audit;
use Illuminate\Cache\RateLimiting\Limit;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\ServiceProvider;
use Illuminate\Support\Str;
use Laravel\Fortify\Contracts\FailedPasswordResetLinkRequestResponse;
use Laravel\Fortify\Events\TwoFactorAuthenticationFailed;
use Laravel\Fortify\Events\ValidTwoFactorAuthenticationCodeProvided;
use Laravel\Fortify\Fortify;

class FortifyServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        $this->app->singleton(FailedPasswordResetLinkRequestResponse::class, PasswordResetLinkRequested::class);
    }

    public function boot(): void
    {
        Fortify::updateUserPasswordsUsing(UpdateUserPassword::class);
        Fortify::resetUserPasswordsUsing(ResetUserPassword::class);

        $this->authenticateActiveUsersOnly();
        $this->registerViews();
        $this->configureRateLimiting();
        $this->countTwoFactorFailures();
    }

    /**
     * A wrong code on the challenge page is written to the security journal and counted
     * with those of the mobile API (see TwoFactorAttempts and EnforceTwoFactorLockout).
     */
    private function countTwoFactorFailures(): void
    {
        Event::listen(function (TwoFactorAuthenticationFailed $event): void {
            Audit::record('login.two-factor-failed', ['account' => $event->user->getAuthIdentifier()]);
            app(TwoFactorAttempts::class)->failed($event->user, 'web');
        });

        Event::listen(fn (ValidTwoFactorAuthenticationCodeProvided $event) => app(TwoFactorAttempts::class)->passed($event->user));
    }

    /**
     * A deactivated account is refused exactly like a wrong password,
     * so the login form does not reveal which accounts exist.
     * Both fields are bounded like the mobile API (Api\LoginRequest): nothing of unlimited
     * size reaches the hash or the security journal.
     */
    private function authenticateActiveUsersOnly(): void
    {
        Fortify::authenticateUsing(function (Request $request): ?User {
            $request->validate([
                'email' => ['required', 'string', 'max:255'],
                'password' => ['required', 'string', 'max:255'],
            ]);

            return app(CredentialChecker::class)->check(
                $request->string('email')->toString(),
                $request->string('password')->toString(),
            );
        });
    }

    /**
     * Fortify is headless: tell it which Blade view to render for each screen.
     */
    private function registerViews(): void
    {
        Fortify::loginView(fn () => view('auth.login'));
        Fortify::requestPasswordResetLinkView(fn () => view('auth.forgot-password'));
        Fortify::resetPasswordView(fn (Request $request) => view('auth.reset-password', ['request' => $request]));
        Fortify::twoFactorChallengeView(fn () => view('auth.two-factor-challenge'));
        Fortify::confirmPasswordView(fn () => view('auth.confirm-password'));
    }

    private function configureRateLimiting(): void
    {
        // The website and the mobile API share the same rule.
        RateLimiter::for('login', fn (Request $request): array => $this->loginLimits($request));
        RateLimiter::for('api-login', fn (Request $request): array => $this->loginLimits($request));

        // Five attempts per minute on the two-factor code of one pending login.
        RateLimiter::for('two-factor', function (Request $request) {
            return Limit::perMinute(5)->by((string) $request->session()->get('login.id'));
        });

        // Applied to every Fortify route. The login form and the two-factor challenge have
        // their own limiters above; the pages and the logout need none. What is limited
        // here is every other form where a secret can be guessed.
        RateLimiter::for('fortify', function (Request $request) {
            return match (true) {
                $request->routeIs('password.email') => Limit::perMinute(5)->by('password-reset|'.$request->ip()),
                // The current password, asked again from an open session: whoever holds a
                // stolen session cannot try passwords without limit.
                $request->routeIs('password.confirm.store', 'user-password.update') => Limit::perMinute(5)
                    ->by('current-password|'.$request->user()?->getAuthIdentifier()),
                // The token of a reset link.
                $request->routeIs('password.update') => Limit::perMinute(5)->by('new-password|'.$request->ip()),
                default => Limit::none(),
            };
        });
    }

    /**
     * Five attempts per minute for one e-mail address from one IP address, and twenty
     * per quarter of an hour for one e-mail address whatever the IP address: an attack
     * spread over many machines is slowed down too.
     *
     * @return list<Limit>
     */
    private function loginLimits(Request $request): array
    {
        $email = Str::transliterate(Str::lower((string) $request->string(Fortify::username())));

        $limits = [
            Limit::perMinute(5)->by($email.'|'.$request->ip()),
            Limit::perMinutes(15, 20)->by('account|'.$email),
        ];

        // A public demo is a target: one IP address cannot try many addresses either.
        if (config('demo.enabled')) {
            $limits[] = Limit::perMinute((int) config('demo.logins_per_minute'))->by('demo-login|'.$request->ip());
        }

        return $limits;
    }
}
