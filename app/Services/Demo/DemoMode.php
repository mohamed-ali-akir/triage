<?php

namespace App\Services\Demo;

/**
 * The public demo (DEMO_MODE=true, see config/demo.php). Its locks:
 * - read-only on the server: EnforceDemoReadOnly and ReadOnlyGuard;
 * - no paid AI: AiServiceProvider binds DemoAiProvider, whatever AI_PROVIDER says;
 * - nothing sent: e-mails are discarded, set here;
 * - fictional data rebuilt every night: triage:demo-reset.
 */
class DemoMode
{
    public static function enabled(): bool
    {
        return (bool) config('demo.enabled');
    }

    /**
     * Configuration forced by the demo, whatever .env says. Called when the application boots.
     * Two-factor authentication is not demanded from the staff accounts: read-only, they could
     * never turn it on, and they have no password anyone knows (see DemoSeeder).
     */
    public static function lockDown(): void
    {
        if (! self::enabled()) {
            return;
        }

        config([
            'mail.default' => 'array',
            'security.require_two_factor_for_staff' => false,
        ]);
    }
}
