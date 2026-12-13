<?php

namespace App\Policies;

use App\Enums\TicketStatus;
use App\Models\Ticket;
use App\Models\User;
use Illuminate\Auth\Access\Response;

class TicketPolicy
{
    private const CLOSED_TICKET = 'Ce ticket est clos : la discussion est fermée.';

    /**
     * Every authenticated user has a ticket list (their own tickets).
     */
    public function viewAny(User $user): bool
    {
        return true;
    }

    /**
     * A ticket is visible to its requester and to the support staff.
     */
    public function view(User $user, Ticket $ticket): bool
    {
        return $user->isStaff() || $ticket->requester_id === $user->id;
    }

    /**
     * The mobile application only works on the tickets assigned to its technician:
     * a lost phone opens those tickets, not the whole queue.
     */
    public function accessFromMobile(User $user, Ticket $ticket): Response
    {
        return $user->isTechnician() && $ticket->assignee_id === $user->id
            ? Response::allow()
            : Response::deny('Ce ticket n\'est pas assigné à votre compte.');
    }

    public function create(User $user): bool
    {
        return true;
    }

    /**
     * The requester and the technicians can write in the thread of an open ticket.
     */
    public function reply(User $user, Ticket $ticket): Response
    {
        // The reason is given: the mobile application shows it as it is.
        if (! $ticket->status->isOpen()) {
            return Response::deny(self::CLOSED_TICKET);
        }

        return $user->isTechnician() || $ticket->requester_id === $user->id ? Response::allow() : Response::deny();
    }

    /**
     * The requester and the technicians join files to an open ticket.
     */
    public function attach(User $user, Ticket $ticket): Response
    {
        return $this->reply($user, $ticket);
    }

    /**
     * Internal notes are written by technicians and never shown to the requester.
     */
    public function writeInternalNote(User $user, Ticket $ticket): Response
    {
        if (! $ticket->status->isOpen()) {
            return Response::deny(self::CLOSED_TICKET);
        }

        return $user->isTechnician() ? Response::allow() : Response::deny();
    }

    /**
     * Technicians set the category and the priority of an open ticket.
     */
    public function triage(User $user, Ticket $ticket): bool
    {
        return $ticket->status->isOpen() && $user->isTechnician();
    }

    /**
     * A technician takes a ticket for themselves, unless they already have it.
     */
    public function assign(User $user, Ticket $ticket): bool
    {
        return $user->isTechnician() && $ticket->assignee_id !== $user->id;
    }

    /**
     * The support staff (technicians and administrators) gives a ticket to a chosen technician.
     */
    public function assignTo(User $user, Ticket $ticket): bool
    {
        return $user->isStaff();
    }

    /**
     * The requester gives their opinion once, when the ticket is resolved or closed.
     */
    public function rate(User $user, Ticket $ticket): bool
    {
        return $ticket->requester_id === $user->id
            && in_array($ticket->status, [TicketStatus::Resolved, TicketStatus::Closed], true)
            && ! $ticket->isRated()
            && $ticket->anonymized_at === null;
    }

    /**
     * Who may move the ticket to the given status.
     *
     * This only answers "is this person allowed?". Whether the transition
     * exists at all is the job of the state machine (TicketStatus).
     */
    public function changeStatus(User $user, Ticket $ticket, TicketStatus $to): bool
    {
        $isRequester = $ticket->requester_id === $user->id;
        $isAssignee = $user->isTechnician() && $ticket->assignee_id === $user->id;

        return match ($to) {
            // Reopening a resolved ticket belongs to the requester; otherwise the technician starts or resumes work.
            TicketStatus::InProgress => $ticket->status === TicketStatus::Resolved ? $isRequester : $isAssignee,
            TicketStatus::WaitingUser, TicketStatus::Resolved => $isAssignee,
            TicketStatus::Closed => $isRequester || $isAssignee,
            // These statuses are reached through triage and assignment, never by hand.
            TicketStatus::New, TicketStatus::PendingValidation, TicketStatus::Assigned => false,
        };
    }
}
