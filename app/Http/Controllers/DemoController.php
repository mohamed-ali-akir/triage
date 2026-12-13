<?php

namespace App\Http\Controllers;

use App\Models\User;
use App\Services\Demo\DemoMode;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;

/**
 * Buttons of the login page in demo mode: one per profile, no password.
 * The accounts are fictional and read-only (EnforceDemoReadOnly); they only exist
 * on the database of the demo, rebuilt every night by triage:demo-reset.
 */
class DemoController extends Controller
{
    public function start(Request $request, string $profile): RedirectResponse
    {
        abort_unless(DemoMode::enabled(), 404);

        $email = config("demo.accounts.{$profile}");
        abort_unless(is_string($email), 404);

        $user = User::query()->where('email', $email)->where('is_active', true)->first();

        if ($user === null) {
            return redirect()->route('login')->with('error', 'La démo est en cours de remise à zéro. Réessayez dans une minute.');
        }

        Auth::guard('web')->login($user);
        $request->session()->regenerate();

        return redirect()->route('home');
    }
}
