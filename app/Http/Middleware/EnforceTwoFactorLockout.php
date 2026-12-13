<?php

namespace App\Http\Middleware;

use App\Models\User;
use App\Services\Auth\TwoFactorAttempts;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * The challenge page of Fortify checks no code, not even a right one, while the account is
 * locked by too many wrong codes (see TwoFactorAttempts). The mobile API checks it in
 * Api\V1\AuthController.
 */
class EnforceTwoFactorLockout
{
    public function __construct(private readonly TwoFactorAttempts $attempts) {}

    /**
     * @param  Closure(Request): Response  $next
     */
    public function handle(Request $request, Closure $next): Response
    {
        if (! $request->routeIs('two-factor.login.store')) {
            return $next($request);
        }

        $id = $request->session()->get('login.id');
        $user = $id === null ? null : User::query()->find($id);

        if ($user === null || ! $this->attempts->blocked($user)) {
            return $next($request);
        }

        return $request->expectsJson()
            ? response()->json(['message' => TwoFactorAttempts::MESSAGE, 'errors' => ['code' => [TwoFactorAttempts::MESSAGE]]], 422)
            : redirect()->route('two-factor.login')->withErrors(['code' => TwoFactorAttempts::MESSAGE]);
    }
}
