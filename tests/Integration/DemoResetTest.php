<?php

use App\Models\Ticket;
use App\Models\User;
use App\Services\Ai\AiProvider;
use App\Services\Demo\DemoDatabase;
use App\Services\Demo\DemoMode;
use Illuminate\Support\Facades\DB;

// The reset rebuilds the whole database (migrate:fresh): it cannot run inside the transaction
// of a Feature test, hence here, with tables that are really migrated.

beforeEach(function () {
    config(['demo.enabled' => true, 'demo.database' => DB::connection()->getDatabaseName()]);
    DemoMode::lockDown();
    app()->forgetInstance(AiProvider::class);
});

test('the nightly reset of the demo erases what was added and rebuilds the fictional data', function () {
    // A database of the demo: seeded in demo mode, so it carries the marker.
    $this->seed();
    User::factory()->create(['email' => 'intrus@exemple.test']);

    $this->artisan('triage:demo-reset')
        ->expectsOutputToContain('Démo remise à zéro')
        ->assertSuccessful();

    expect(User::query()->where('email', 'intrus@exemple.test')->exists())->toBeFalse()
        ->and(User::count())->toBe(8)
        ->and(Ticket::count())->toBe(15)
        ->and(DemoDatabase::isMarked())->toBeTrue();

    foreach (config('demo.accounts') as $email) {
        expect(User::query()->where('email', $email)->where('is_active', true)->exists())->toBeTrue();
    }
});

test('the reset refuses a database with data but without the marker of the demo', function () {
    User::factory()->create(['email' => 'vraie.donnee@exemple.test']);

    $this->artisan('triage:demo-reset')
        ->expectsOutputToContain('rien n\'a été effacé')
        ->assertFailed();

    expect(User::query()->where('email', 'vraie.donnee@exemple.test')->exists())->toBeTrue()
        ->and(User::count())->toBe(1);
});
