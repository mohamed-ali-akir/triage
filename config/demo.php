<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Public demo
    |--------------------------------------------------------------------------
    |
    | When enabled, the website becomes a read-only showcase: visitors enter
    | through one button per profile, nothing can be written, no e-mail leaves
    | and the AI is a deterministic simulation. Off by default: when disabled,
    | the application behaves exactly as before.
    |
    | The database of a demo is erased and rebuilt every night
    | (triage:demo-reset): never enable it on a database with real data.
    |
    */

    // Only a real "true" (true, 1, on, yes) turns it on: a cast would read "no" or "off" as true.
    'enabled' => filter_var(env('DEMO_MODE', false), FILTER_VALIDATE_BOOLEAN),

    // Name of the database of the demo (the same value as DB_DATABASE there). triage:demo-reset
    // refuses to erase any other database, and a database with data but without the marker of
    // DemoSeeder. Empty by default: no reset at all.
    'database' => env('DEMO_DATABASE'),

    // One fictional account per profile of the application (created by DemoSeeder).
    'accounts' => [
        'utilisateur' => 'julie.moreau@triage.test',
        'technicien' => 'tech1@triage.test',
        'administrateur' => 'admin@triage.test',
    ],

    // Entries into the demo per minute and per IP address.
    'entries_per_minute' => (int) env('DEMO_ENTRIES_PER_MINUTE', 10),

    // Login attempts per minute and per IP address, whatever the e-mail address.
    'logins_per_minute' => (int) env('DEMO_LOGINS_PER_MINUTE', 10),

    // Time of the nightly reset (24-hour clock, timezone of the application).
    'reset_at' => env('DEMO_RESET_AT', '04:00'),

];
