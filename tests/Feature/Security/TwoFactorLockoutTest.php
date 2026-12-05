<?php

use App\Models\User;
use Illuminate\Support\Facades\File;
use PragmaRX\Google2FA\Google2FA;

/*
 * OWASP audit of 5 December 2026, finding A07-1 (docs/OWASP.md).
 *
 * A code of six digits is only a second factor if it cannot be guessed. The per-minute limits
 * (5 codes a minute on the website, 20 logins a quarter of an hour on the API, counted apart)
 * still let whoever knows the password try about 9,000 codes a day: a few percent of luck
 * each day. Wrong codes are therefore counted per account, on the website and on the mobile
 * API together, and the second factor is locked for a day after ten of them.
 */

beforeEach(function () {
    $this->user = User::factory()->technician()->withTwoFactor()->create(['email' => 'secure@exemple.test']);
});

function codeShownByAuthenticator(User $user): string
{
    return app(Google2FA::class)->getCurrentOtp(decrypt($user->refresh()->two_factor_secret));
}

/**
 * Wrong codes typed on the challenge page, one a minute: the per-minute limit is not what is tested.
 */
function typeWrongCodesOnWebsite(int $times): void
{
    foreach (range(1, $times) as $attempt) {
        test()->travel(61)->seconds();
        test()->post('/two-factor-challenge', ['code' => '000000'])->assertSessionHasErrors('code');
    }
}

function mobileLogin(array $overrides = [])
{
    return test()->postJson('/api/v1/login', array_merge([
        'email' => 'secure@exemple.test',
        'password' => 'password',
        'device_name' => 'Pixel de test',
    ], $overrides));
}

function typeWrongCodesOnMobile(int $times): void
{
    foreach (range(1, $times) as $attempt) {
        test()->travel(61)->seconds();
        mobileLogin(['code' => '000000'])->assertUnprocessable()->assertJsonValidationErrors('code');
    }
}

test('after ten wrong codes on the website, even the right code is refused', function () {
    $this->post('/login', ['email' => $this->user->email, 'password' => 'password'])
        ->assertRedirect('/two-factor-challenge');

    typeWrongCodesOnWebsite(10);

    $this->post('/two-factor-challenge', ['code' => codeShownByAuthenticator($this->user)])
        ->assertSessionHasErrors(['code' => 'Trop de codes de double authentification refusés : la connexion à ce compte est bloquée pour 24 heures au plus. Prévenez un administrateur si ce n\'est pas vous.']);

    $this->assertGuest();
});

test('a recovery code is refused too while the account is locked', function () {
    $this->post('/login', ['email' => $this->user->email, 'password' => 'password']);

    typeWrongCodesOnWebsite(10);

    $this->post('/two-factor-challenge', ['recovery_code' => $this->user->recoveryCodes()[0]])
        ->assertSessionHasErrors('code');

    $this->assertGuest();
});

test('the lock is lifted after a day', function () {
    $this->post('/login', ['email' => $this->user->email, 'password' => 'password']);

    typeWrongCodesOnWebsite(10);

    $this->travel(1)->days();

    $this->post('/two-factor-challenge', ['code' => codeShownByAuthenticator($this->user)])
        ->assertRedirect('/');

    $this->assertAuthenticatedAs($this->user);
});

test('after ten wrong codes on the mobile API, even the right code is refused', function () {
    typeWrongCodesOnMobile(10);

    mobileLogin(['code' => codeShownByAuthenticator($this->user)])
        ->assertUnprocessable()
        ->assertJsonValidationErrors(['code' => 'Trop de codes de double authentification refusés']);

    expect($this->user->tokens()->count())->toBe(0);
});

test('the website and the mobile API share the same count', function () {
    typeWrongCodesOnMobile(5);

    $this->post('/login', ['email' => $this->user->email, 'password' => 'password']);

    typeWrongCodesOnWebsite(5);

    $this->post('/two-factor-challenge', ['code' => codeShownByAuthenticator($this->user)])
        ->assertSessionHasErrors('code');
    $this->assertGuest();

    mobileLogin(['code' => codeShownByAuthenticator($this->user)])
        ->assertUnprocessable()
        ->assertJsonValidationErrors('code');
});

test('a right code starts the count again', function () {
    $this->post('/login', ['email' => $this->user->email, 'password' => 'password']);
    typeWrongCodesOnWebsite(9);

    // A recovery code: the code of the authenticator is kept for the second login
    // (a code is accepted only once).
    $this->post('/two-factor-challenge', ['recovery_code' => $this->user->recoveryCodes()[0]])->assertRedirect('/');
    $this->assertAuthenticatedAs($this->user);

    $this->post('/logout');
    $this->post('/login', ['email' => $this->user->email, 'password' => 'password']);
    typeWrongCodesOnWebsite(9);

    $this->post('/two-factor-challenge', ['code' => codeShownByAuthenticator($this->user)])->assertRedirect('/');
    $this->assertAuthenticatedAs($this->user);
});

test('an account without two-factor authentication is not concerned', function () {
    $user = User::factory()->create();

    $this->post('/login', ['email' => $user->email, 'password' => 'password'])->assertRedirect('/');
    $this->assertAuthenticatedAs($user);
});

describe('the security journal', function () {
    beforeEach(function () {
        $this->journal = storage_path('framework/testing/audit-two-factor.log');
        File::ensureDirectoryExists(dirname($this->journal));
        File::delete($this->journal);

        config(['logging.channels.audit' => ['driver' => 'single', 'path' => $this->journal, 'level' => 'info']]);
    });

    afterEach(fn () => File::delete($this->journal));

    test('records the wrong codes of the website and the lock', function () {
        $this->post('/login', ['email' => $this->user->email, 'password' => 'password']);

        typeWrongCodesOnWebsite(10);

        $journal = File::get($this->journal);

        expect($journal)->toContain('login.two-factor-failed')
            ->toContain('two-factor.locked')
            ->toContain('"account":'.$this->user->id);
    });
});
