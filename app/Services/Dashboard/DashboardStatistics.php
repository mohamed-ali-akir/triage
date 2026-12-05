<?php

namespace App\Services\Dashboard;

use App\Enums\AiSuggestionStatus;
use App\Enums\TicketStatus;
use App\Models\AiLog;
use App\Models\AiSuggestion;
use App\Models\Category;
use App\Models\Ticket;
use Illuminate\Support\Carbon;

/**
 * Computes the figures of the administrator dashboard.
 *
 * Durations and delays are computed in PHP rather than in SQL: date arithmetic
 * is written differently on MySQL and SQLite, and the volumes of a small
 * company (a few thousand tickets) do not need more.
 *
 * The tickets are read by blocks, with the few columns a figure needs: the memory
 * used stays the same whatever the number of tickets. The controller keeps these
 * figures a few minutes (see DashboardController).
 */
class DashboardStatistics
{
    // Tickets read at a time when a figure has to look at each of them.
    private const BLOCK = 500;

    /**
     * @return list<array{label: string, count: int}>
     */
    public function ticketsByStatus(): array
    {
        $counts = Ticket::query()->toBase()->selectRaw('status, COUNT(*) as total')->groupBy('status')->pluck('total', 'status');

        return array_map(fn (TicketStatus $status): array => [
            'label' => $status->label(),
            'count' => (int) ($counts[$status->value] ?? 0),
        ], TicketStatus::cases());
    }

    /**
     * Largest category first; tickets not triaged yet come last.
     *
     * @return list<array{label: string, count: int}>
     */
    public function ticketsByCategory(): array
    {
        $rows = Category::query()
            ->withCount('tickets')
            ->get()
            ->map(fn (Category $category): array => ['label' => $category->name, 'count' => (int) $category->tickets_count])
            ->filter(fn (array $row): bool => $row['count'] > 0)
            ->sortByDesc('count')
            ->values()
            ->all();

        $untriaged = Ticket::query()->whereNull('category_id')->count();

        if ($untriaged > 0) {
            $rows[] = ['label' => 'Non triés', 'count' => $untriaged];
        }

        return $rows;
    }

    /**
     * The figures that read every ticket: average minutes to take and to resolve a ticket,
     * counted from its creation, and the summary of the target delays.
     *
     * The resolved tickets are read once for the resolution delay and the target delays.
     *
     * @return array{take: float|null, resolve: float|null, sla: array{open: int, late: int, resolved_on_time: int, resolved_total: int}}
     */
    public function delays(): array
    {
        $sla = ['open' => 0, 'late' => 0, 'resolved_on_time' => 0, 'resolved_total' => 0];

        Ticket::query()
            ->whereNotIn('status', [TicketStatus::Resolved, TicketStatus::Closed])
            ->select(['id', 'status', 'priority', 'created_at', 'taken_at'])
            ->lazyById(self::BLOCK)
            ->each(function (Ticket $ticket) use (&$sla): void {
                $sla['open']++;
                $sla['late'] += $ticket->isLate() ? 1 : 0;
            });

        $resolved = 0;
        $minutesToResolve = 0.0;

        Ticket::query()
            ->whereNotNull('resolved_at')
            ->select(['id', 'priority', 'created_at', 'resolved_at'])
            ->lazyById(self::BLOCK)
            ->each(function (Ticket $ticket) use (&$sla, &$resolved, &$minutesToResolve): void {
                $resolved++;
                $minutesToResolve += $ticket->created_at->diffInMinutes($ticket->resolved_at);

                // Null without a priority: such a ticket has no target delay.
                $onTime = $ticket->wasResolvedOnTime();

                if ($onTime !== null) {
                    $sla['resolved_total']++;
                    $sla['resolved_on_time'] += $onTime ? 1 : 0;
                }
            });

        return [
            'take' => $this->averageMinutesToTake(),
            'resolve' => $resolved === 0 ? null : $minutesToResolve / $resolved,
            'sla' => $sla,
        ];
    }

    /**
     * What requesters think of the resolution of their tickets: average score out of 5,
     * number of opinions, and how many tickets received each score (5 first).
     *
     * @return array{average: float|null, count: int, by_score: list<array{label: string, count: int}>}
     */
    public function satisfaction(): array
    {
        $counts = Ticket::query()->toBase()
            ->whereNotNull('satisfaction_score')
            ->selectRaw('satisfaction_score, COUNT(*) as total')
            ->groupBy('satisfaction_score')
            ->pluck('total', 'satisfaction_score');

        $count = (int) $counts->sum();
        $sum = $counts->reduce(fn (int $carry, int|string $total, int|string $score): int => $carry + (int) $score * (int) $total, 0);

        return [
            'average' => $count === 0 ? null : round($sum / $count, 1),
            'count' => $count,
            'by_score' => array_map(
                fn (int $score): array => ['label' => "{$score} / 5", 'count' => (int) ($counts[$score] ?? 0)],
                [5, 4, 3, 2, 1],
            ),
        ];
    }

    /**
     * What technicians did with the suggestions of the AI.
     *
     * @return list<array{status: AiSuggestionStatus, count: int}>
     */
    public function suggestionsByStatus(): array
    {
        $counts = AiSuggestion::query()->toBase()->selectRaw('status, COUNT(*) as total')->groupBy('status')->pluck('total', 'status');

        return array_map(fn (AiSuggestionStatus $status): array => [
            'status' => $status,
            'count' => (int) ($counts[$status->value] ?? 0),
        ], AiSuggestionStatus::cases());
    }

    /**
     * AI usage for each of the last days, most recent first. Days without any call are listed with zeros.
     *
     * @return list<array{day: Carbon, calls: int, failures: int, input_tokens: int, output_tokens: int, cost: float}>
     */
    public function aiUsageByDay(int $days = 14): array
    {
        $since = now()->subDays($days - 1)->startOfDay();

        // The database adds up each day itself: one row per day comes back, not one per call.
        // DATE() is written the same way on MySQL, MariaDB and SQLite.
        $totals = AiLog::query()
            ->toBase()
            ->where('created_at', '>=', $since)
            ->selectRaw('DATE(created_at) as day, COUNT(*) as calls, SUM(CASE WHEN success = 0 THEN 1 ELSE 0 END) as failures, SUM(input_tokens) as input_tokens, SUM(output_tokens) as output_tokens, SUM(estimated_cost_usd) as cost')
            ->groupByRaw('DATE(created_at)')
            ->get()
            ->keyBy('day');

        $rows = [];

        for ($offset = 0; $offset < $days; $offset++) {
            $day = now()->subDays($offset)->startOfDay();
            $total = $totals->get($day->toDateString());

            $rows[] = [
                'day' => $day,
                'calls' => (int) ($total->calls ?? 0),
                'failures' => (int) ($total->failures ?? 0),
                'input_tokens' => (int) ($total->input_tokens ?? 0),
                'output_tokens' => (int) ($total->output_tokens ?? 0),
                'cost' => (float) ($total->cost ?? 0),
            ];
        }

        return $rows;
    }

    /**
     * Calls, tokens and cost for each purpose (classification, reply, duplicates, evaluation).
     *
     * @return list<array{purpose: string, calls: int, tokens: int, cost: float}>
     */
    public function aiUsageByPurpose(): array
    {
        return AiLog::query()
            ->toBase()
            ->selectRaw('purpose, COUNT(*) as calls, SUM(input_tokens + output_tokens) as tokens, SUM(estimated_cost_usd) as cost')
            ->groupBy('purpose')
            ->orderByDesc('calls')
            ->get()
            ->map(fn (object $row): array => [
                'purpose' => (string) $row->purpose,
                'calls' => (int) $row->calls,
                'tokens' => (int) $row->tokens,
                'cost' => (float) $row->cost,
            ])
            ->all();
    }

    private function averageMinutesToTake(): ?float
    {
        $count = 0;
        $minutes = 0.0;

        Ticket::query()
            ->whereNotNull('taken_at')
            ->select(['id', 'created_at', 'taken_at'])
            ->lazyById(self::BLOCK)
            ->each(function (Ticket $ticket) use (&$count, &$minutes): void {
                $count++;
                $minutes += $ticket->created_at->diffInMinutes($ticket->taken_at);
            });

        return $count === 0 ? null : $minutes / $count;
    }
}
