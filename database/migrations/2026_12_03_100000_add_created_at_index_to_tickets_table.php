<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * The search for duplicates reads the recent tickets, newest first (created_at in a window,
     * sorted on it, 200 at most), and the release of stuck tickets looks for old "new" tickets.
     * A simple index, without any foreign key: the rollback removes it safely.
     */
    public function up(): void
    {
        Schema::table('tickets', function (Blueprint $table) {
            $table->index('created_at');
        });
    }

    public function down(): void
    {
        Schema::table('tickets', function (Blueprint $table) {
            $table->dropIndex(['created_at']);
        });
    }
};
