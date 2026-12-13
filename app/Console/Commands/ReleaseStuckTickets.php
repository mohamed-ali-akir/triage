<?php

namespace App\Console\Commands;

use App\Enums\TicketStatus;
use App\Enums\TriageMode;
use App\Exceptions\InvalidTicketTransition;
use App\Models\Ticket;
use App\Services\Tickets\TicketWorkflow;
use Illuminate\Console\Command;

class ReleaseStuckTickets extends Command
{
    protected $signature = 'triage:release-stuck';

    protected $description = 'Send to manual triage the tickets that have been waiting for the AI for too long';

    /**
     * Covers the case where the queue worker is stopped: no ticket stays "new" for ever.
     */
    public function handle(TicketWorkflow $workflow): int
    {
        $limit = now()->subMinutes((int) config('ai.stuck_after_minutes'));

        $tickets = Ticket::query()
            ->where('status', TicketStatus::New)
            ->where('created_at', '<', $limit);

        $released = 0;

        // Read by blocks: after a long stop of the worker, many tickets can be waiting.
        foreach ($tickets->lazyById(200) as $ticket) {
            try {
                $workflow->queueForValidation($ticket, TriageMode::Manual);
                $released++;
            } catch (InvalidTicketTransition) {
                // The AI finished this ticket in the meantime: nothing to release, go on with the others.
            }
        }

        $this->info("{$released} ticket(s) envoyé(s) en tri manuel.");

        return self::SUCCESS;
    }
}
