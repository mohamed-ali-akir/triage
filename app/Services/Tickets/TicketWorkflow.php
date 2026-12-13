<?php

namespace App\Services\Tickets;

use App\Enums\TicketEventType;
use App\Enums\TicketPriority;
use App\Enums\TicketStatus;
use App\Enums\TriageMode;
use App\Exceptions\InvalidTicketTransition;
use App\Exceptions\TicketNotAssignable;
use App\Models\Category;
use App\Models\Ticket;
use App\Models\User;
use Illuminate\Support\Facades\DB;

/**
 * The only place in the application that changes the state of a ticket.
 * Every change is validated, then written to the history in the same transaction.
 *
 * The row of the ticket is locked while it is validated and changed: two requests
 * about the same ticket run one after the other, and the second one is judged on
 * what the first one really left in the database.
 */
class TicketWorkflow
{
    public function __construct(private readonly TicketNotifier $notifier) {}

    /**
     * Move a ticket to another status.
     *
     * @param  User|null  $actor  null when the system makes the change
     *
     * @throws InvalidTicketTransition
     */
    public function transition(Ticket $ticket, TicketStatus $to, ?User $actor = null): Ticket
    {
        return DB::transaction(function () use ($ticket, $to, $actor): Ticket {
            // The status is read again under the lock, not taken from a page opened a while ago.
            $from = $this->lock($ticket)->status;

            if (! $from->canTransitionTo($to)) {
                throw InvalidTicketTransition::between($from, $to);
            }

            $ticket->status = $to;
            $this->updateDates($ticket, $from, $to);
            $ticket->save();

            $this->record($ticket, TicketEventType::StatusChanged, $from->value, $to->value, $actor);
            $this->notifier->statusChanged($ticket, $to, $actor);

            return $ticket;
        });
    }

    /**
     * The triage is prepared (by the AI, or not at all): the ticket now waits
     * for a technician. This is the only way out of the "new" status.
     */
    public function queueForValidation(Ticket $ticket, TriageMode $mode): Ticket
    {
        $ticket->triage_mode = $mode;

        return $this->transition($ticket, TicketStatus::PendingValidation);
    }

    /**
     * Set the category and the priority of a ticket (manual triage).
     * Only the values that really change are written to the history.
     */
    public function triage(Ticket $ticket, Category $category, TicketPriority $priority, ?User $actor = null): Ticket
    {
        return DB::transaction(function () use ($ticket, $category, $priority, $actor): Ticket {
            // The old values are read again under the lock: two technicians who triage the same
            // ticket at once each see what the other one really wrote, and the history stays true.
            $current = $this->lock($ticket);
            $oldCategoryId = $current->category_id;
            $oldPriority = $current->priority;

            $ticket->category_id = $category->id;
            $ticket->priority = $priority;
            $ticket->save();

            if ($oldCategoryId !== $category->id) {
                $this->record(
                    $ticket,
                    TicketEventType::CategoryChanged,
                    $oldCategoryId === null ? null : (string) $oldCategoryId,
                    (string) $category->id,
                    $actor,
                );
            }

            if ($oldPriority !== $priority) {
                $this->record($ticket, TicketEventType::PriorityChanged, $oldPriority?->value, $priority->value, $actor);
            }

            return $ticket;
        });
    }

    /**
     * Give the ticket to a technician.
     * A ticket waiting for validation becomes "assigned"; a ticket already
     * in progress keeps its status and only changes hands.
     *
     * @throws TicketNotAssignable
     */
    public function assign(Ticket $ticket, User $technician, ?User $actor = null): Ticket
    {
        // Who decided: the technician themselves, or the colleague who gave them the ticket.
        $actor ??= $technician;

        return DB::transaction(function () use ($ticket, $technician, $actor): Ticket {
            $current = $this->lock($ticket);

            // Two technicians pressed "Prendre en charge" at the same moment: the second one
            // is told, instead of silently taking the ticket away from the first.
            if ($current->assignee_id !== $ticket->assignee_id) {
                throw TicketNotAssignable::changedHands();
            }

            if (! $current->status->acceptsAssignment()) {
                throw TicketNotAssignable::wrongStatus($current->status);
            }

            if (! $current->isTriaged()) {
                throw TicketNotAssignable::notTriaged();
            }

            $ticket->status = $current->status;
            $previousAssigneeId = $ticket->assignee_id;

            $ticket->assignee_id = $technician->id;
            $ticket->save();

            $this->record(
                $ticket,
                TicketEventType::Assigned,
                $previousAssigneeId === null ? null : (string) $previousAssigneeId,
                (string) $technician->id,
                $actor,
            );

            if ($ticket->status === TicketStatus::PendingValidation) {
                $this->transition($ticket, TicketStatus::Assigned, $actor);
            }

            if (! $actor->is($technician)) {
                $this->notifier->assigned($ticket, $technician);
            }

            return $ticket;
        });
    }

    /**
     * Write the first line of the history when a ticket is created.
     */
    public function recordCreation(Ticket $ticket, User $requester): void
    {
        $this->record($ticket, TicketEventType::Created, null, null, $requester);
    }

    /**
     * Keep the three tracked dates in sync with the status.
     */
    private function updateDates(Ticket $ticket, TicketStatus $from, TicketStatus $to): void
    {
        if ($to === TicketStatus::Assigned) {
            $ticket->taken_at = now();
        }

        if ($to === TicketStatus::Resolved) {
            $ticket->resolved_at = now();
        }

        // A reopened ticket is not resolved any more.
        if ($from === TicketStatus::Resolved && $to === TicketStatus::InProgress) {
            $ticket->resolved_at = null;
        }

        if ($to === TicketStatus::Closed) {
            $ticket->closed_at = now();
        }
    }

    /**
     * Lock the row of the ticket until the end of the transaction and return what the
     * database holds at that moment. (SQLite, used by the tests, has no row lock: it
     * locks the whole database while it writes, which gives the same guarantee.)
     */
    private function lock(Ticket $ticket): Ticket
    {
        return Ticket::query()->lockForUpdate()->findOrFail($ticket->getKey());
    }

    private function record(Ticket $ticket, TicketEventType $type, ?string $old, ?string $new, ?User $actor): void
    {
        $ticket->events()->create([
            'user_id' => $actor?->id,
            'type' => $type,
            'old_value' => $old,
            'new_value' => $new,
        ]);
    }
}
