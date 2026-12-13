<?php

use App\Enums\TicketPriority;
use App\Enums\TicketStatus;
use App\Http\Controllers\Api\V1\AuthController;
use App\Models\Category;
use App\Models\Ticket;
use App\Models\TicketMessage;
use App\Models\User;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Notification;
use Illuminate\Support\Facades\URL;
use Illuminate\Testing\TestResponse;

/*
 * Contract of the mobile API, shared with the iOS application (docs/API.md, "Contrat de l'API").
 *
 * Each test sends one real request and compares the answer with contracts/api-v1/<name>.json.
 * The Swift tests decode the same files: when this test fails, the API changed, and the
 * mobile applications must be checked before the files are written again with:
 *
 *     UPDATE_CONTRACTS=1 php artisan test --filter=ApiContract
 *
 * Every value that reaches the JSON is fixed here (dates, names, addresses, texts), so the
 * files only change when the API does. The single exception is the token returned by the
 * login, which is random: it is replaced by CONTRACT_TOKEN (see recordContract()).
 */

const CONTRACT_TOKEN = '1|contract-token';

// Headers the client reads. Everything else (dates, cookies, cache) is left out of the files.
const CONTRACT_HEADERS = ['retry-after'];

function contractPath(string $name): string
{
    return base_path("contracts/api-v1/{$name}.json");
}

/**
 * Write the answer to its file (UPDATE_CONTRACTS=1), or compare it with the file.
 */
function recordContract(string $name, TestResponse $response): void
{
    $content = (string) $response->getContent();
    $body = $content === '' ? null : json_decode($content, true, flags: JSON_THROW_ON_ERROR);

    // The only normalization: the plain text token is random.
    if (is_array($body) && isset($body['token'])) {
        $body['token'] = CONTRACT_TOKEN;
    }

    $headers = [];
    foreach (CONTRACT_HEADERS as $header) {
        if ($response->headers->has($header)) {
            $headers[$header] = $response->headers->get($header);
        }
    }

    $contract = [
        'status' => $response->getStatusCode(),
        // An empty list would be written [] and decoded as a list: keep it an object.
        'headers' => (object) $headers,
        'body' => $body,
    ];

    $path = contractPath($name);

    if (filter_var(getenv('UPDATE_CONTRACTS'), FILTER_VALIDATE_BOOLEAN)) {
        if (! is_dir(dirname($path))) {
            mkdir(dirname($path), 0755, true);
        }

        file_put_contents($path, json_encode($contract, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES)."\n");
        expect($path)->toBeFile();

        return;
    }

    expect(file_exists($path))->toBeTrue("The contract file contracts/api-v1/{$name}.json is missing. Write it with: UPDATE_CONTRACTS=1 php artisan test --filter=ApiContract");

    $expected = json_decode((string) file_get_contents($path), true, flags: JSON_THROW_ON_ERROR);
    $actual = json_decode((string) json_encode($contract), true, flags: JSON_THROW_ON_ERROR);

    expect($actual)->toBe($expected, "The answer no longer matches contracts/api-v1/{$name}.json. If the change is wanted, check the mobile applications, then run: UPDATE_CONTRACTS=1 php artisan test --filter=ApiContract");
}

/**
 * Authenticate the next request with a real Sanctum token of the given technician.
 */
function withTechnicianToken(User $technician): void
{
    $token = $technician->createToken('iPhone de Thomas', [AuthController::TOKEN_ABILITY], now()->addMinutes((int) config('sanctum.expiration')));

    test()->withToken($token->plainTextToken);
}

function contractLogin(array $overrides = []): TestResponse
{
    return test()->postJson('/api/v1/login', array_merge([
        'email' => 'thomas.bernard@triage.test',
        'password' => 'password',
        'device_name' => 'iPhone de Thomas',
    ], $overrides));
}

describe('API contract', function () {
    beforeEach(function () {
        // Pin everything the answers depend on, whatever the .env file says.
        $this->previousTimezone = date_default_timezone_get();
        date_default_timezone_set('Europe/Paris');
        Carbon::setTestNow(Carbon::parse('2026-11-23 10:00:00', 'Europe/Paris'));
        config([
            'app.timezone' => 'Europe/Paris',
            'app.url' => 'http://localhost',
            // As in production: no stack trace in the error answers.
            'app.debug' => false,
            'app.locale' => 'fr',
            'sanctum.expiration' => 60 * 24 * 7,
            'security.require_two_factor_for_staff' => false,
        ]);
        app()->setLocale('fr');
        // The links of the pagination are built from the root of the request, read from APP_URL at boot.
        URL::forceRootUrl('http://localhost');
        Notification::fake();

        // Created in this order, so the identifiers are the same in every file.
        $this->thomas = User::factory()->technician()->create(['name' => 'Thomas Bernard', 'email' => 'thomas.bernard@triage.test']);
        $this->julie = User::factory()->technician()->create(['name' => 'Julie Moreau', 'email' => 'julie.moreau@triage.test']);
        $this->karim = User::factory()->create(['name' => 'Karim Benali', 'email' => 'karim.benali@triage.test']);
        $this->marc = User::factory()->create(['name' => 'Marc Dubois', 'email' => 'marc.dubois@triage.test']);
        $this->sophie = User::factory()->technician()->withTwoFactor()->create(['name' => 'Sophie Lambert', 'email' => 'sophie.lambert@triage.test']);

        $network = Category::factory()->create(['name' => 'Réseau', 'slug' => 'reseau']);
        $accounts = Category::factory()->create(['name' => 'Accès et comptes', 'slug' => 'acces-et-comptes']);
        $hardware = Category::factory()->create(['name' => 'Matériel', 'slug' => 'materiel']);

        // 1. In progress, high priority, past its deadline (created on the 21st, 8 hours allowed).
        $this->vpn = contractTicket([
            'title' => 'Impossible de se connecter au VPN depuis mon domicile',
            'description' => "Depuis lundi, le client VPN affiche « Délai d'attente dépassé » dès que je me connecte depuis chez moi. Au bureau, tout fonctionne.",
            'status' => TicketStatus::InProgress,
            'priority' => TicketPriority::High,
            'category_id' => $network->id,
            'requester_id' => $this->karim->id,
            'assignee_id' => $this->thomas->id,
            'taken_at' => '2026-11-21 07:15:00',
            'created_at' => '2026-11-21 06:08:00',
            'updated_at' => '2026-11-21 08:29:00',
        ]);

        contractMessage($this->vpn, $this->karim, 'Toujours impossible ce matin, même après avoir redémarré la box.', false, '2026-11-21 07:02:00');
        contractMessage($this->vpn, $this->thomas, 'Pouvez-vous me dire quelle version du client VPN est installée ?', false, '2026-11-21 08:29:00');
        contractMessage($this->vpn, $this->thomas, "Le certificat du serveur VPN a expiré hier : renouvellement demandé à l'équipe réseau.", true, '2026-11-21 08:35:00');

        // 2. Assigned this morning, critical, not taken yet but still on time.
        $this->windows = contractTicket([
            'title' => 'Mot de passe Windows oublié après mes congés',
            'description' => 'De retour de congés, je ne me souviens plus de mon mot de passe et mon compte est verrouillé.',
            'status' => TicketStatus::Assigned,
            'priority' => TicketPriority::Critical,
            'category_id' => $accounts->id,
            'requester_id' => $this->marc->id,
            'assignee_id' => $this->thomas->id,
            'created_at' => '2026-11-23 09:30:00',
            'updated_at' => '2026-11-23 09:42:00',
        ]);

        // 3. Waiting for the requester, low priority, without category.
        contractTicket([
            'title' => 'Écran secondaire qui clignote',
            'description' => 'Mon deuxième écran clignote plusieurs fois par heure depuis le déménagement du bureau.',
            'status' => TicketStatus::WaitingUser,
            'priority' => TicketPriority::Low,
            'category_id' => null,
            'requester_id' => $this->karim->id,
            'assignee_id' => $this->thomas->id,
            'taken_at' => '2026-11-22 16:10:00',
            'created_at' => '2026-11-22 15:00:00',
            'updated_at' => '2026-11-22 16:20:00',
        ]);

        // 4. Closed: only listed when asked for, and no message is accepted any more.
        $this->printer = contractTicket([
            'title' => 'Imprimante du 2e étage hors service',
            'description' => "L'imprimante du 2e étage affiche « Bourrage papier » alors qu'il n'y a plus de papier coincé.",
            'status' => TicketStatus::Closed,
            'priority' => TicketPriority::Normal,
            'category_id' => $hardware->id,
            'requester_id' => $this->marc->id,
            'assignee_id' => $this->thomas->id,
            'taken_at' => '2026-11-18 09:20:00',
            'resolved_at' => '2026-11-18 11:45:00',
            'closed_at' => '2026-11-19 09:00:00',
            'created_at' => '2026-11-18 09:05:00',
            'updated_at' => '2026-11-19 09:00:00',
        ]);

        // 5. Assigned to a colleague: the phone of Thomas may not open it.
        $this->ofColleague = contractTicket([
            'title' => 'Licence Office expirée sur le poste de l\'accueil',
            'description' => 'Word et Excel passent en lecture seule au démarrage.',
            'status' => TicketStatus::InProgress,
            'priority' => TicketPriority::Normal,
            'category_id' => $accounts->id,
            'requester_id' => $this->marc->id,
            'assignee_id' => $this->julie->id,
            'taken_at' => '2026-11-23 08:15:00',
            'created_at' => '2026-11-23 08:00:00',
            'updated_at' => '2026-11-23 08:15:00',
        ]);
    });

    afterEach(function () {
        Carbon::setTestNow();
        date_default_timezone_set($this->previousTimezone);
    });

    test('successful login', function () {
        recordContract('login-success', contractLogin());
    });

    test('refused credentials', function () {
        recordContract('login-invalid-credentials', contractLogin(['password' => 'mauvais-mot-de-passe']));
    });

    test('two-factor code required', function () {
        recordContract('login-two-factor-required', contractLogin(['email' => 'sophie.lambert@triage.test', 'device_name' => 'iPhone de Sophie']));
    });

    test('account that is not a technician', function () {
        recordContract('login-not-technician', contractLogin(['email' => 'karim.benali@triage.test', 'device_name' => 'iPhone de Karim']));
    });

    test('too many login attempts', function () {
        foreach (range(1, 5) as $attempt) {
            contractLogin(['password' => 'mauvais-mot-de-passe'])->assertUnprocessable();
        }

        recordContract('login-too-many-attempts', contractLogin(['password' => 'mauvais-mot-de-passe']));
    });

    test('profile', function () {
        withTechnicianToken($this->thomas);

        recordContract('me', $this->getJson('/api/v1/me'));
    });

    test('list of tickets', function () {
        withTechnicianToken($this->thomas);

        recordContract('tickets-index', $this->getJson('/api/v1/tickets'));
    });

    test('list of tickets filtered by status', function () {
        withTechnicianToken($this->thomas);

        recordContract('tickets-index-closed', $this->getJson('/api/v1/tickets?status=closed'));
    });

    test('detail of a ticket', function () {
        withTechnicianToken($this->thomas);

        recordContract('ticket-show', $this->getJson("/api/v1/tickets/{$this->vpn->id}"));
    });

    test('ticket of another technician', function () {
        withTechnicianToken($this->thomas);

        recordContract('ticket-show-forbidden', $this->getJson("/api/v1/tickets/{$this->ofColleague->id}"));
    });

    test('unknown ticket', function () {
        withTechnicianToken($this->thomas);

        recordContract('ticket-show-not-found', $this->getJson('/api/v1/tickets/999'));
    });

    test('status changed', function () {
        withTechnicianToken($this->thomas);

        recordContract('ticket-status-update', $this->patchJson("/api/v1/tickets/{$this->windows->id}/status", ['status' => 'in_progress']));
    });

    test('forbidden transition', function () {
        withTechnicianToken($this->thomas);

        recordContract('ticket-status-forbidden-transition', $this->patchJson("/api/v1/tickets/{$this->windows->id}/status", ['status' => 'resolved']));
    });

    test('message created', function () {
        withTechnicianToken($this->thomas);

        recordContract('ticket-message-created', $this->postJson("/api/v1/tickets/{$this->vpn->id}/messages", [
            'body' => 'Le certificat est renouvelé : pouvez-vous réessayer de vous connecter ?',
        ]));
    });

    test('invalid message', function () {
        withTechnicianToken($this->thomas);

        recordContract('ticket-message-invalid', $this->postJson("/api/v1/tickets/{$this->vpn->id}/messages", ['body' => '']));
    });

    test('message on a closed ticket', function () {
        withTechnicianToken($this->thomas);

        recordContract('ticket-message-closed', $this->postJson("/api/v1/tickets/{$this->printer->id}/messages", ['body' => 'Encore un mot.']));
    });

    test('request without a token', function () {
        recordContract('unauthenticated', $this->getJson('/api/v1/tickets'));
    });

    test('logout', function () {
        withTechnicianToken($this->thomas);

        recordContract('logout', $this->postJson('/api/v1/logout'));
    });
})->skip(
    fn (): bool => DB::connection()->getDriverName() !== 'sqlite',
    'The API contract is only written on SQLite: on MySQL, auto-incremented identifiers are not rolled back with the transaction, so the answers would not be reproducible.',
);

/**
 * @param  array<string, mixed>  $attributes
 */
function contractTicket(array $attributes): Ticket
{
    return Ticket::factory()->create($attributes);
}

function contractMessage(Ticket $ticket, User $author, string $body, bool $isInternal, string $at): TicketMessage
{
    return TicketMessage::factory()->create([
        'ticket_id' => $ticket->id,
        'user_id' => $author->id,
        'body' => $body,
        'is_internal' => $isInternal,
        'created_at' => $at,
        'updated_at' => $at,
    ]);
}
