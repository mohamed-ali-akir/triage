<?php

use App\Services\Demo\DemoMode;
use Illuminate\Support\Facades\Schedule;

// Scheduled tasks. In production, one cron entry runs "php artisan schedule:run" every minute.

// No ticket stays "new" for ever if the AI or the queue worker is down.
Schedule::command('triage:release-stuck')->everyFiveMinutes();

// A resolved ticket nobody reopened is closed after a few days.
Schedule::command('triage:close-resolved')->dailyAt('02:00');

// Expired tokens of the mobile application are deleted from the database.
Schedule::command('sanctum:prune-expired --hours=24')->daily();

// GDPR: erase the content of tickets closed or resolved for longer than the retention period.
Schedule::command('triage:purge-old-tickets')->dailyAt('03:00');

// Public demo only (DEMO_MODE): the database is erased and filled again with fictional data.
// Always declared, run only in demo mode: the condition is read when the task is due, not when
// this file is loaded. The command checks again that the database is the demo one.
Schedule::command('triage:demo-reset')
    ->dailyAt((string) config('demo.reset_at'))
    ->when(fn (): bool => DemoMode::enabled());
