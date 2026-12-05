<?php

use App\Exceptions\TicketWorkflowException;
use App\Http\Middleware\AddSecurityHeaders;
use App\Http\Middleware\EnforceDemoReadOnly;
use App\Http\Middleware\EnforceTwoFactorLockout;
use App\Http\Middleware\EnsureAccountIsSecured;
use App\Http\Middleware\EnsureUserIsActive;
use Illuminate\Auth\AuthenticationException;
use Illuminate\Contracts\Session\Middleware\AuthenticatesSessions;
use Illuminate\Foundation\Application;
use Illuminate\Foundation\Configuration\Exceptions;
use Illuminate\Foundation\Configuration\Middleware;
use Illuminate\Http\Request;
use Symfony\Component\HttpKernel\Exception\HttpExceptionInterface;

return Application::configure(basePath: dirname(__DIR__))
    ->withRouting(
        web: __DIR__.'/../routes/web.php',
        api: __DIR__.'/../routes/api.php',
        commands: __DIR__.'/../routes/console.php',
        health: '/up',
    )
    ->withMiddleware(function (Middleware $middleware): void {
        $middleware->append(AddSecurityHeaders::class);

        // A session opened with an old password is closed as soon as the password changes.
        $middleware->authenticateSessions();

        $middleware->web(append: [
            EnsureUserIsActive::class,
            EnsureAccountIsSecured::class,
            // The two-factor challenge refuses every code while the account is locked.
            EnforceTwoFactorLockout::class,
            // Public demo only (DEMO_MODE): nothing can be written. Does nothing otherwise.
            EnforceDemoReadOnly::class,
        ]);

        $middleware->api(append: [EnforceDemoReadOnly::class]);

        // A write of the demo is refused as soon as the rate limit has counted it, before the
        // session check, the bindings and the policies. Appended last, the lock ran after
        // AuthenticateSession, which fails (error 500) when the default guard is not a session
        // guard, for example after a request authenticated by Sanctum in the same application.
        $middleware->prependToPriorityList(before: AuthenticatesSessions::class, prepend: EnforceDemoReadOnly::class);

        // The "api" rate limit is defined in AppServiceProvider.
        $middleware->throttleApi();
    })
    ->withExceptions(function (Exceptions $exceptions): void {
        $exceptions->shouldRenderJsonWhen(
            fn (Request $request) => $request->is('api/*') || $request->expectsJson(),
        );

        // A forbidden transition is a normal business error, not a crash:
        // explain it to the user instead of showing an error 500.
        // The API answers in French, like the rest of the application, and never names an internal
        // class (the 404 of Eloquent would: "No query results for model [App\\Models\\Ticket]").
        $exceptions->render(function (HttpExceptionInterface $exception, Request $request) {
            if (! $request->is('api/*')) {
                return null;
            }

            $status = $exception->getStatusCode();
            $given = $exception->getMessage();

            $message = match ($status) {
                // A refusal of a Policy keeps its own reason, when it gives one.
                403 => $given !== '' && $given !== 'This action is unauthorized.' ? $given : 'Action non autorisée.',
                404 => 'Ressource introuvable.',
                429 => 'Trop de requêtes. Réessayez dans un instant.',
                default => null,
            };

            return $message === null ? null : response()->json(['message' => $message], $status, $exception->getHeaders());
        });

        $exceptions->render(function (AuthenticationException $exception, Request $request) {
            return $request->is('api/*')
                ? response()->json(['message' => 'Session absente ou expirée : reconnectez-vous.'], 401)
                : null;
        });

        $exceptions->render(function (TicketWorkflowException $exception, Request $request) {
            if ($request->is('api/*') || $request->expectsJson()) {
                return response()->json(['message' => $exception->getMessage()], 422);
            }

            return back()->with('error', $exception->getMessage());
        });
    })->create();
