<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Marker of the database of the public demo: only DemoSeeder, in demo mode, writes a row.
     * Empty everywhere else, so triage:demo-reset refuses to erase a database with real data
     * (see App\Services\Demo\DemoDatabase).
     */
    public function up(): void
    {
        Schema::create('demo_marker', function (Blueprint $table) {
            $table->id();
            $table->timestamp('seeded_at');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('demo_marker');
    }
};
