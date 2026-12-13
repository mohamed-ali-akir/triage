<?php

namespace App\Http\Controllers\Api\V1;

use App\Enums\TicketStatus;
use App\Http\Controllers\Controller;
use App\Http\Resources\TicketResource;
use App\Models\Ticket;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Support\Facades\Gate;

class TicketController extends Controller
{
    // The detail carries the latest messages only, like the web page when it opens:
    // a thread of several hundred messages is not sent to a phone in one answer.
    public const MESSAGES_SHOWN = 50;

    /**
     * The tickets assigned to the technician, most urgent first.
     * Closed tickets are left out unless a status is asked for.
     */
    public function index(Request $request): AnonymousResourceCollection
    {
        $status = TicketStatus::tryFrom((string) $request->query('status'));

        $tickets = Ticket::query()
            ->with(['requester', 'assignee', 'category'])
            ->where('assignee_id', $request->user()->id)
            ->inStatusOrNotClosed($status)
            ->orderByUrgency()
            ->paginate(20)
            // The links to the other pages keep the filter (?status=…).
            ->withQueryString();

        return TicketResource::collection($tickets);
    }

    public function show(Request $request, Ticket $ticket): TicketResource
    {
        Gate::authorize('view', $ticket);

        // Same rule as the web: the scope decides which messages this user may read.
        $visible = fn ($query) => $query->visibleTo($request->user());

        $ticket->load([
            'requester', 'assignee', 'category',
            'messages' => fn ($query) => $visible($query)
                ->with('author')
                ->reorder()
                ->latest('created_at')
                ->latest('id')
                ->limit(self::MESSAGES_SHOWN),
        ]);
        $ticket->loadCount(['messages as visible_messages_count' => $visible]);

        // Read newest first to keep the latest ones, shown oldest first like the web.
        $ticket->setRelation('messages', $ticket->messages->reverse()->values());

        return new TicketResource($ticket);
    }
}
