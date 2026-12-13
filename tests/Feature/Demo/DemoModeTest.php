<?php

use App\Enums\TicketStatus;
use App\Enums\UserRole;
use App\Exceptions\DemoReadOnlyException;
use App\Livewire\TicketThread;
use App\Models\AiLog;
use App\Models\Category;
use App\Models\KbArticle;
use App\Models\Ticket;
use App\Models\TicketMessage;
use App\Models\User;
use App\Services\Ai\AiProvider;
use App\Services\Ai\Providers\DemoAiProvider;
use App\Services\Ai\Providers\FakeAiProvider;
use App\Services\Ai\TicketClassifier;
use App\Services\Demo\DemoDatabase;
use App\Services\Demo\DemoMode;
use App\Services\Demo\ReadOnlyGuard;
use Database\Seeders\ReferenceDataSeeder;
use Illuminate\Console\Scheduling\Event;
use Illuminate\Console\Scheduling\Schedule;
use Illuminate\Contracts\Console\Kernel;
use Illuminate\Database\Events\QueryExecuted;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Notification;
use Illuminate\Support\Facades\Route;
use Livewire\Livewire;

/*
 * The public demo (DEMO_MODE): read-only on the server, simulated AI, nothing sent,
 * rebuilt every night. And when it is off, nothing changes.
 */

/**
 * Turn the demo on, as if DEMO_MODE=true had been read when the application booted.
 */
function enableDemo(): void
{
    config(['demo.enabled' => true]);
    DemoMode::lockDown();
    app()->forgetInstance(AiProvider::class);
}

/**
 * Every write statement on business data that really reached the database.
 *
 * @return ArrayObject<int, string>
 */
function recordWrites(): ArrayObject
{
    $writes = new ArrayObject;

    DB::listen(function (QueryExecuted $query) use ($writes): void {
        if (ReadOnlyGuard::writesData($query->sql)) {
            $writes[] = $query->sql;
        }
    });

    return $writes;
}

/**
 * A ticket the user may open, chosen like the application decides it (TicketPolicy::view).
 * The order is explicit: without it, MySQL and SQLite may not return the same row.
 */
function ticketVisibleTo(User $user): Ticket
{
    $ticket = Ticket::query()->orderBy('id')->get()->first(fn (Ticket $ticket): bool => $user->can('view', $ticket));

    expect($ticket)->not->toBeNull("Aucun ticket visible par {$user->email} dans les données de démo.");

    return $ticket;
}

/**
 * A server of the demo that passes every other point of triage:check-deployment.
 */
function configureDemoServer(): void
{
    enableDemo();
    test()->seed();
    app()->detectEnvironment(fn () => 'production');
    config([
        'app.debug' => false,
        'app.url' => 'https://demo.exemple.test',
        'session.secure' => true,
        'database.connections.'.config('database.default').'.username' => 'triage',
    ]);
}

/**
 * The nightly reset, as declared in routes/console.php.
 */
function demoResetTask(): Event
{
    // The console routes are loaded by the console kernel, with the scheduled tasks.
    app(Kernel::class)->bootstrap();

    return collect(app(Schedule::class)->events())
        ->sole(fn (Event $event): bool => str_contains((string) $event->command, 'triage:demo-reset'));
}

beforeEach(function () {
    Http::preventStrayRequests();
});

describe('when the demo mode is off (default)', function () {
    it('is off unless DEMO_MODE says otherwise', function () {
        expect(config('demo.enabled'))->toBeFalse()
            ->and(DemoMode::enabled())->toBeFalse();
    });

    it('reads DEMO_MODE as a real boolean: « no » or « off » never turn it on', function (?string $value, bool $enabled) {
        $read = function () use ($value): bool {
            foreach (['_ENV', '_SERVER'] as $variables) {
                if ($value === null) {
                    unset($GLOBALS[$variables]['DEMO_MODE']);
                } else {
                    $GLOBALS[$variables]['DEMO_MODE'] = $value;
                }
            }

            try {
                return (require base_path('config/demo.php'))['enabled'];
            } finally {
                unset($_ENV['DEMO_MODE'], $_SERVER['DEMO_MODE']);
            }
        };

        expect($read())->toBe($enabled);
    })->with([
        'absent' => [null, false],
        'vide' => ['', false],
        'false' => ['false', false],
        '0' => ['0', false],
        'no' => ['no', false],
        'off' => ['off', false],
        'n\'importe quoi' => ['peut-être', false],
        'true' => ['true', true],
        '1' => ['1', true],
        'on' => ['on', true],
        'yes' => ['yes', true],
    ]);

    it('has no demo entry and no demo banner', function () {
        $this->get('/login')->assertOk()->assertDontSee('Essayer la démo');
        $this->post('/demo/technicien')->assertNotFound();
        $this->assertGuest();

        $this->actingAs(User::factory()->create())->get('/tickets')->assertOk()->assertDontSee('Mode démo');
    });

    it('keeps writing, with the configured AI provider and mailer', function () {
        $user = User::factory()->create();

        $this->actingAs($user)->post('/tickets', [
            'title' => 'Imprimante du deuxième étage en panne',
            'description' => 'Plus rien ne sort depuis ce matin.',
        ])->assertRedirect();

        expect(Ticket::count())->toBe(1)
            ->and(app(AiProvider::class))->toBeInstanceOf(FakeAiProvider::class)
            ->and(config('mail.default'))->toBe('array')
            ->and(app(ReadOnlyGuard::class)->isActive())->toBeFalse();
    });

    it('never runs the reset and refuses to erase the database', function () {
        $user = User::factory()->create();

        expect(demoResetTask()->filtersPass(app()))->toBeFalse();

        $this->artisan('triage:demo-reset')
            ->expectsOutputToContain('DEMO_MODE')
            ->assertFailed();

        expect($user->fresh())->not->toBeNull();
    });
});

describe('the entry into the demo', function () {
    beforeEach(function () {
        enableDemo();
        $this->seed();
    });

    it('offers one button per profile on the login page', function () {
        $this->get('/login')->assertOk()
            ->assertSee('Essayer la démo')
            ->assertSee(route('demo.start', 'utilisateur'))
            ->assertSee(route('demo.start', 'technicien'))
            ->assertSee(route('demo.start', 'administrateur'));
    });

    it('logs the visitor into the fictional account of the profile', function (string $profile, UserRole $role) {
        $this->post(route('demo.start', $profile))->assertRedirect(route('home'));

        $this->assertAuthenticated();
        expect(Auth::user()->role)->toBe($role)
            ->and(Auth::user()->email)->toEndWith('@triage.test');

        $this->followingRedirects()->get('/')->assertOk()->assertSee('Mode démo');
    })->with([
        ['utilisateur', UserRole::User],
        ['technicien', UserRole::Technician],
        ['administrateur', UserRole::Admin],
    ]);

    it('knows no other profile', function () {
        $this->post('/demo/root')->assertNotFound();
        $this->assertGuest();
    });

    it('waits for the reset when the account is not available', function () {
        User::query()->update(['is_active' => false]);

        $this->post(route('demo.start', 'technicien'))
            ->assertRedirect(route('login'))
            ->assertSessionHas('error');
        $this->assertGuest();
    });

    it('gives the accounts a password nobody knows', function () {
        foreach (config('demo.accounts') as $email) {
            expect(Hash::check('password', User::query()->where('email', $email)->sole()->password))->toBeFalse();
        }
    });

    it('is rate limited per IP address', function () {
        config(['demo.entries_per_minute' => 2]);

        foreach (range(1, 2) as $entry) {
            $this->post(route('demo.start', 'utilisateur'))->assertRedirect(route('home'));
            Auth::guard('web')->logout();
        }

        $this->post(route('demo.start', 'utilisateur'))->assertTooManyRequests();
    });

    it('rate limits the login form per IP address, whatever the e-mail address', function () {
        config(['demo.logins_per_minute' => 3]);

        foreach (['a', 'b', 'c'] as $name) {
            $this->post('/login', ['email' => "{$name}@exemple.test", 'password' => 'mauvais-mot-de-passe'])
                ->assertSessionHasErrors('email');
        }

        $this->post('/login', ['email' => 'd@exemple.test', 'password' => 'mauvais-mot-de-passe'])
            ->assertTooManyRequests();
    });
});

describe('nothing can be written from the demo', function () {
    beforeEach(function () {
        enableDemo();
        $this->seed();
    });

    // These requests only open or close a session; the Livewire requests are covered below.
    $allowed = ['login.store', 'logout', 'demo.start', 'default-livewire.update', 'livewire.update'];

    it('refuses every write route of the website and of the API', function (string $profile) use ($allowed) {
        Notification::fake();
        $user = User::query()->where('email', config("demo.accounts.{$profile}"))->sole();
        // A ticket the profile may see: the refusal must come from the demo lock, not from the policy.
        $ticket = ticketVisibleTo($user);
        $counts = ['tickets' => Ticket::count(), 'messages' => TicketMessage::count(), 'users' => User::count(), 'categories' => Category::count()];
        $writes = recordWrites();
        $tested = 0;
        // Every route is tried, and every route that was not refused is listed at the end.
        $notRefused = [];

        foreach (Route::getRoutes()->getRoutes() as $route) {
            $methods = array_diff($route->methods(), ['GET', 'HEAD', 'OPTIONS']);

            if ($methods === [] || in_array($route->getName(), $allowed, true)) {
                continue;
            }

            // Real identifiers: the request must reach the demo lock, not stop at a 404.
            $uri = preg_replace_callback('/\{(\w+)\??\}/', fn (array $match): string => match ($match[1]) {
                'ticket' => (string) $ticket->id,
                'profile' => 'technicien',
                'notification' => (string) ($user->notifications()->value('id') ?? '00000000-0000-0000-0000-000000000000'),
                // MySQL does not roll the identifiers back with the test transaction: never assume « 1 ».
                'user' => (string) $user->id,
                'category' => (string) Category::query()->orderBy('id')->value('id'),
                'kb_article' => (string) KbArticle::query()->orderBy('id')->value('id'),
                default => '1',
            }, $route->uri());

            foreach ($methods as $method) {
                // A refusal of the previous request must not be read as the refusal of this one.
                session()->forget('error');
                $this->actingAs($user);
                $response = $this->call($method, '/'.ltrim((string) $uri, '/'), [
                    'title' => 'Écrit pendant la démo',
                    'description' => 'Ne doit jamais être enregistré.',
                    'body' => 'Ne doit jamais être enregistré.',
                    'name' => 'Pirate',
                    'email' => 'pirate@exemple.test',
                    'role' => 'admin',
                    'status' => 'closed',
                ]);

                $refused = in_array($response->getStatusCode(), [401, 403], true)
                    || ($response->isRedirect() && session('error') === DemoReadOnlyException::MESSAGE);

                if (! $refused) {
                    $notRefused[] = "{$method} /{$route->uri()} (statut {$response->getStatusCode()})";
                }

                $tested++;
            }
        }

        expect($notRefused)->toBe([], 'Routes d\'écriture non refusées : '.implode(', ', $notRefused).'.')
            ->and($tested)->toBeGreaterThan(25)
            ->and($writes->getArrayCopy())->toBe([])
            ->and(['tickets' => Ticket::count(), 'messages' => TicketMessage::count(), 'users' => User::count(), 'categories' => Category::count()])->toBe($counts)
            ->and($user->fresh()->role->value)->toBe($user->role->value);
        Notification::assertNothingSent();
    })->with(['utilisateur', 'technicien', 'administrateur']);

    it('tells the visitor why, and keeps what they typed', function () {
        $this->post(route('demo.start', 'utilisateur'));

        $this->from('/tickets/create')->post('/tickets', ['title' => 'Mon écran clignote', 'description' => 'Depuis ce matin.'])
            ->assertRedirect('/tickets/create')
            ->assertSessionHas('error', DemoReadOnlyException::MESSAGE)
            ->assertSessionHasInput('title', 'Mon écran clignote');

        $this->get('/tickets/create')->assertSee(DemoReadOnlyException::MESSAGE);
    });

    it('refuses the forms open to visitors, so no e-mail can be sent', function () {
        Notification::fake();

        $this->post('/forgot-password', ['email' => 'admin@triage.test'])->assertSessionHas('error', DemoReadOnlyException::MESSAGE);
        $this->postJson('/api/v1/login', ['email' => 'tech1@triage.test', 'password' => 'password', 'device_name' => 'x'])
            ->assertForbidden()
            ->assertJson(['message' => DemoReadOnlyException::MESSAGE]);

        Notification::assertNothingSent();
    });

    it('cannot send a message from the thread (Livewire)', function () {
        $technician = User::query()->where('email', config('demo.accounts.technicien'))->sole();
        $ticket = Ticket::query()->where('assignee_id', $technician->id)->where('status', '!=', TicketStatus::Closed)->firstOrFail();
        $messages = TicketMessage::count();

        Livewire::actingAs($technician)->test(TicketThread::class, ['ticket' => $ticket])
            ->set('body', 'Message envoyé pendant la démo')
            ->call('post')
            ->assertHasErrors(['body']);

        expect(TicketMessage::count())->toBe($messages);
    });

    it('shows every page of every profile without writing anything', function (string $profile, array $pages) {
        $writes = recordWrites();
        $this->post(route('demo.start', $profile));
        $user = Auth::user();
        // Real identifiers, read from the seeded data: on MySQL they do not start at 1.
        $ids = ['{ticket}' => (string) ticketVisibleTo($user)->id, '{user}' => (string) $user->id];

        foreach ($pages as $page) {
            $this->get(strtr($page, $ids))->assertOk();
        }

        expect($writes->getArrayCopy())->toBe([]);
    })->with([
        ['utilisateur', ['/tickets', '/tickets/create', '/kb', '/notifications', '/profile']],
        ['technicien', ['/queue', '/tickets', '/tickets/{ticket}', '/kb', '/notifications', '/profile']],
        ['administrateur', ['/tickets/{ticket}', '/admin/dashboard', '/admin/users', '/admin/users/{user}/edit', '/admin/categories', '/admin/kb-articles', '/admin/ai-logs']],
    ]);
});

describe('the last lock: the database itself', function () {
    it('refuses business writes and lets reads, sessions and the cache through', function () {
        $guard = app(ReadOnlyGuard::class);
        $user = User::factory()->create(['name' => 'Avant']);

        $guard->activate();

        try {
            expect(fn () => $user->update(['name' => 'Après']))->toThrow(DemoReadOnlyException::class)
                ->and(fn () => User::factory()->create())->toThrow(DemoReadOnlyException::class)
                ->and(fn () => DB::table('users')->delete())->toThrow(DemoReadOnlyException::class)
                ->and(User::query()->count())->toBe(1);

            DB::table('cache')->insert(['key' => 'demo', 'value' => 'x', 'expiration' => time() + 60]);
        } finally {
            $guard->deactivate();
        }

        expect($user->fresh()->name)->toBe('Avant');
    });

    it('recognises a write statement', function (string $sql, bool $writes) {
        expect(ReadOnlyGuard::writesData($sql))->toBe($writes);
    })->with([
        ['select * from "tickets"', false],
        ['  SELECT count(*) FROM `users`', false],
        ['insert into "tickets" ("title") values (?)', true],
        ['insert or ignore into "ticket_events" values (?)', true],
        ['update `users` set `role` = ?', true],
        ['delete from "notifications" where "id" = ?', true],
        ['replace into `cache_locks` values (?)', false],
        ['insert into "sessions" ("id") values (?)', false],
        ['delete from `cache` where `key` = ?', false],
        ['drop table "users"', true],
        ['truncate table `tickets`', true],
        ['alter table "users" add column "x" integer', true],
    ]);
});

describe('the AI of the demo', function () {
    beforeEach(function () {
        // Everything a real call would need: it must still never be built.
        config(['ai.enabled' => true, 'ai.provider' => 'anthropic', 'ai.anthropic.api_key' => 'sk-ant-cle-de-test']);
        enableDemo();
        $this->seed(ReferenceDataSeeder::class);
    });

    it('is the simulation, whatever AI_PROVIDER says: no real client is built', function () {
        $provider = app(AiProvider::class);

        expect($provider)->toBeInstanceOf(DemoAiProvider::class)
            ->and($provider->name())->toBe('demo');
    });

    it('classifies a ticket the same way every time, for free and without any HTTP request', function () {
        $ticket = Ticket::factory()->create([
            'title' => 'Imprimante bloquée',
            'description' => 'L\'imprimante du service comptable affiche une erreur, impossible d\'imprimer les factures.',
        ]);
        $classifier = app(TicketClassifier::class);

        $first = $classifier->classify($ticket);
        $second = $classifier->classify($ticket);

        expect($first->category->slug)->toBe('materiel')
            ->and($first->priority->value)->toBe('high')
            ->and($second->category->slug)->toBe($first->category->slug)
            ->and($second->priority)->toBe($first->priority)
            ->and($second->confidence)->toBe($first->confidence);

        $logs = AiLog::query()->get();
        expect($logs)->toHaveCount(2)
            ->and($logs->pluck('provider')->unique()->all())->toBe(['demo'])
            ->and($logs->sum('estimated_cost_usd'))->toEqual(0);
        Http::assertNothingSent();
    });

    it('falls back on « autre » when no keyword matches', function () {
        $ticket = Ticket::factory()->create(['title' => 'Question', 'description' => 'Une question générale sur le support.']);

        $classification = app(TicketClassifier::class)->classify($ticket);

        expect($classification->category->slug)->toBe('autre')
            ->and($classification->priority->value)->toBe('normal');
    });
});

describe('the nightly reset', function () {
    it('is scheduled every night in demo mode', function () {
        $this->artisan('schedule:list')->expectsOutputToContain('triage:demo-reset')->assertSuccessful();

        // Declared whatever the mode: whether it runs is decided when it is due.
        expect(demoResetTask()->filtersPass(app()))->toBeFalse();

        enableDemo();

        expect(demoResetTask()->filtersPass(app()))->toBeTrue()
            ->and(demoResetTask()->expression)->toBe('0 4 * * *');
    });

    it('never erases a database that is not the demo one, even with DEMO_MODE on', function (Closure $configure, string $reason) {
        enableDemo();
        $this->seed(ReferenceDataSeeder::class);
        $user = User::factory()->create(['email' => 'vraie.donnee@exemple.test']);
        $ticket = Ticket::factory()->create();
        $configure();
        $queries = [];
        DB::listen(function (QueryExecuted $query) use (&$queries): void {
            $queries[] = $query->sql;
        });

        $this->artisan('triage:demo-reset')
            ->expectsOutputToContain("rien n'a été effacé : {$reason}")
            ->doesntExpectOutputToContain('Démo remise à zéro')
            ->assertFailed();

        expect($user->fresh())->not->toBeNull()
            ->and($ticket->fresh())->not->toBeNull()
            ->and(collect($queries)->filter(fn (string $sql): bool => ReadOnlyGuard::writesData($sql))->all())->toBe([]);
    })->with([
        'DEMO_DATABASE absent' => [fn () => config(['demo.database' => null]), 'DEMO_DATABASE n\'est pas renseigné'],
        'une autre base' => [fn () => config(['demo.database' => 'triage_demo']), 'DEMO_DATABASE ne désigne pas la base courante'],
        'la bonne base, sans repère' => [fn () => config(['demo.database' => DB::connection()->getDatabaseName()]), 'la base contient des données mais pas le repère de la démo'],
    ]);

    it('marks the database it seeds in demo mode, and only there', function () {
        $this->seed();
        expect(DemoDatabase::isMarked())->toBeFalse();

        enableDemo();
        $this->seed();
        config(['demo.database' => DB::connection()->getDatabaseName()]);

        expect(DemoDatabase::isMarked())->toBeTrue()
            ->and(DemoDatabase::refusal())->toBeNull();
    });

    it('lets the reset build a brand new database, which has nothing to lose', function () {
        config(['demo.database' => DB::connection()->getDatabaseName()]);

        expect(User::query()->exists())->toBeFalse()
            ->and(DemoDatabase::refusal())->toBeNull();
    });

    it('passes the deployment check of a demo', function () {
        configureDemoServer();

        $this->artisan('triage:check-deployment')
            ->expectsOutputToContain('Démo : aucun e-mail ne part')
            ->expectsOutputToContain('Démo : l\'IA est simulée')
            ->assertSuccessful();
    });

    it('fails the deployment check when the AI really used is not the simulation', function () {
        configureDemoServer();
        // Whatever the reason (a binding changed, a provider resolved too early): a real client.
        app()->instance(AiProvider::class, new FakeAiProvider);

        $this->artisan('triage:check-deployment')
            ->expectsOutputToContain('Le fournisseur d\'IA utilisé est « fake »')
            ->assertFailed();
    });
});
