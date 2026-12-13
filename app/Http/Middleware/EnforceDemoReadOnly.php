<?php

namespace App\Http\Middleware;

use App\Exceptions\DemoReadOnlyException;
use App\Services\Demo\DemoMode;
use App\Services\Demo\ReadOnlyGuard;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * The public demo is read-only, on the server and not only in the interface.
 *
 * Lock 1: every request that is not a read is refused, except the few that open or close a
 * session and the Livewire requests (a filter of the queue is a POST too).
 * Lock 2: while any other request runs, the database refuses to write (ReadOnlyGuard),
 * which also covers the Livewire actions and anything this list forgot.
 * Does nothing when the demo mode is off.
 */
class EnforceDemoReadOnly
{
    // Open or close a session: they write nothing but the session and the security journal.
    private const SESSION_ROUTES = ['login.store', 'logout', 'demo.start'];

    // Livewire 4 names its update route "default-livewire.update" (or "<prefix>livewire.update").
    private const LIVEWIRE_ROUTES = ['*livewire.update'];

    public function __construct(private readonly ReadOnlyGuard $guard) {}

    /**
     * @param  Closure(Request): Response  $next
     */
    public function handle(Request $request, Closure $next): Response
    {
        if (! DemoMode::enabled() || $request->routeIs(...self::SESSION_ROUTES)) {
            return $next($request);
        }

        if (! $request->isMethodSafe() && ! $request->routeIs(...self::LIVEWIRE_ROUTES)) {
            return $this->refuse($request);
        }

        $this->guard->activate();

        try {
            return $next($request);
        } finally {
            // The session is saved after this middleware, and a test may write after a request.
            $this->guard->deactivate();
        }
    }

    private function refuse(Request $request): Response
    {
        if ($request->is('api/*') || $request->expectsJson()) {
            return response()->json(['message' => DemoReadOnlyException::MESSAGE], 403);
        }

        return back()->withInput($request->except('password', 'password_confirmation', 'current_password', 'token', 'code', 'recovery_code'))
            ->with('error', DemoReadOnlyException::MESSAGE);
    }
}
