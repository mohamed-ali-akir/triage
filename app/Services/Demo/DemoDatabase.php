<?php

namespace App\Services\Demo;

use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Second lock of the nightly reset, independent of DEMO_MODE: the database about to be erased
 * must be the one of the demo.
 * - its name is given on purpose in DEMO_DATABASE (config demo.database);
 * - and it is either brand new (no user at all: nothing to lose) or carries the marker row
 *   that only DemoSeeder writes, in demo mode.
 * A database with real data never has the marker: even with both variables set by mistake,
 * the reset refuses to touch it.
 */
class DemoDatabase
{
    public const MARKER_TABLE = 'demo_marker';

    /**
     * Why this database must not be erased, or null when it is the database of the demo.
     */
    public static function refusal(): ?string
    {
        $expected = config('demo.database');
        $current = DB::connection()->getDatabaseName();

        if (! is_string($expected) || $expected === '') {
            return 'DEMO_DATABASE n\'est pas renseigné : donnez-lui le nom de la base de la démo.';
        }

        if ($expected !== $current) {
            return "DEMO_DATABASE ne désigne pas la base courante (« {$current} »).";
        }

        if (Schema::hasTable('users') && DB::table('users')->exists() && ! self::isMarked()) {
            return 'la base contient des données mais pas le repère de la démo (table '.self::MARKER_TABLE.').';
        }

        return null;
    }

    public static function isMarked(): bool
    {
        return Schema::hasTable(self::MARKER_TABLE) && DB::table(self::MARKER_TABLE)->exists();
    }

    /**
     * Called by DemoSeeder in demo mode only. The table exists everywhere (a migration) but stays
     * empty on any other database.
     */
    public static function mark(): void
    {
        DB::table(self::MARKER_TABLE)->insert(['seeded_at' => now()]);
    }
}
