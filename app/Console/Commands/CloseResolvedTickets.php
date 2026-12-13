<?php

namespace App\Console\Commands;

use App\Enums\TicketStatus;
use App\Exceptions\InvalidTicketTransition;
use App\Models\Ticket;
use App\Services\Tickets\TicketWorkflow;
use Illuminate\Console\Command;

class CloseResolvedTickets extends Command
{
    protected $signature = 'triage:close-resolved';

    protected $description = 'Close the tickets that have been resolved for several days without any reaction of the requester';

    public function handle(TicketWorkflow $workflow): int
    {
        $days = (int) config('tickets.auto_close_days');

        // Without this, a ticket whose requester never comes back stays "resolved" for ever.
        $tickets = Ticket::query()
            ->where('status', TicketStatus::Resolved)
            ->where('resolved_at', '<', now()->subDays($days));

        $closed = 0;

        // Read by blocks, so that a long backlog never sits in memory at once.
        // The requester is told about the closing: read with the block, not once per ticket.
        foreach ($tickets->with('requester')->lazyById(200) as $ticket) {
            try {
                // No actor: the history shows that the system closed the ticket.
                $workflow->transition($ticket, TicketStatus::Closed);
                $closed++;
            } catch (InvalidTicketTransition) {
                // Reopened by its requester in the meantime: left open, go on with the others.
            }
        }

        $this->info("{$closed} ticket(s) clos automatiquement.");

        return self::SUCCESS;
    }
}
