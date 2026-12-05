<?php

namespace App\Services\Demo;

use App\Exceptions\DemoReadOnlyException;
use Illuminate\Database\Connection;
use Illuminate\Support\Facades\DB;

/**
 * Last lock of the public demo: while it is active, the database refuses every statement
 * that would write business data, whatever the code path (controller, Livewire, job run
 * synchronously, model event...). Only the tables of the framework itself stay writable,
 * because a session, a rate limit or a queued job is not data of the demo.
 */
class ReadOnlyGuard
{
    private const FRAMEWORK_TABLES = ['sessions', 'cache', 'cache_locks', 'jobs', 'job_batches', 'failed_jobs'];

    private bool $active = false;

    /** @var array<int, true> connections that already carry the check, by object id */
    private array $watched = [];

    public function activate(): void
    {
        $this->watch(DB::connection());
        $this->active = true;
    }

    public function deactivate(): void
    {
        $this->active = false;
    }

    public function isActive(): bool
    {
        return $this->active;
    }

    /**
     * Whether the SQL statement changes something other than a framework table.
     * Anything that is not plainly a read (DDL included) counts as a write.
     */
    public static function writesData(string $sql, string $tablePrefix = ''): bool
    {
        if (preg_match('/^\s*(select|pragma|show|explain|describe|set|savepoint|release|begin|commit|rollback)\b/i', $sql) === 1) {
            return false;
        }

        // insert, insert or ignore / insert ignore, replace, update, delete: read the table name.
        $pattern = '/^\s*(?:insert(?:\s+or\s+\w+|\s+ignore)?\s+into|replace\s+into|update(?:\s+ignore)?|delete\s+from)\s+[`"\[]?([\w.]+)/i';

        if (preg_match($pattern, $sql, $matches) === 1) {
            $table = $matches[1];

            if ($tablePrefix !== '' && str_starts_with($table, $tablePrefix)) {
                $table = substr($table, strlen($tablePrefix));
            }

            return ! in_array($table, self::FRAMEWORK_TABLES, true);
        }

        return true;
    }

    private function watch(Connection $connection): void
    {
        $id = spl_object_id($connection);

        if (isset($this->watched[$id])) {
            return;
        }

        $this->watched[$id] = true;

        $connection->beforeExecuting(function (string $query) use ($connection): void {
            if ($this->active && self::writesData($query, $connection->getTablePrefix())) {
                throw new DemoReadOnlyException;
            }
        });
    }
}
