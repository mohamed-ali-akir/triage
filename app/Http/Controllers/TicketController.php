<?php

namespace App\Http\Controllers;

use App\Actions\Tickets\CreateTicket;
use App\Actions\Tickets\StoreTicketAttachments;
use App\Enums\TicketPriority;
use App\Enums\UserRole;
use App\Http\Requests\StoreTicketRequest;
use App\Models\Category;
use App\Models\Ticket;
use App\Models\User;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Gate;
use Illuminate\View\View;

class TicketController extends Controller
{
    /**
     * The tickets requested by the current user.
     */
    public function index(Request $request): View
    {
        Gate::authorize('viewAny', Ticket::class);

        $tickets = $request->user()->requestedTickets()
            ->with(['category', 'assignee'])
            ->latest()
            ->paginate(15);

        return view('tickets.index', ['tickets' => $tickets]);
    }

    public function create(): View
    {
        Gate::authorize('create', Ticket::class);

        return view('tickets.create');
    }

    public function store(StoreTicketRequest $request, CreateTicket $createTicket, StoreTicketAttachments $storeAttachments): RedirectResponse
    {
        Gate::authorize('create', Ticket::class);

        /** @var array{title: string, description: string} $data */
        $data = $request->safe()->only(['title', 'description']);

        // One transaction: a file the disk refuses leaves no ticket without its attachments,
        // and the AI jobs (sent after the commit) never start for a ticket that was rolled back.
        $ticket = DB::transaction(function () use ($request, $data, $createTicket, $storeAttachments): Ticket {
            $ticket = $createTicket->handle($request->user(), $data);
            $storeAttachments->handle($ticket, $request->user(), $request->file('attachments', []));

            return $ticket;
        });

        return redirect()->route('tickets.show', $ticket)
            ->with('success', 'Votre ticket a été enregistré. Un technicien va le prendre en charge.');
    }

    public function show(Request $request, Ticket $ticket): View
    {
        Gate::authorize('view', $ticket);

        $ticket->load(['requester.department', 'assignee', 'category', 'events.user', 'pendingSuggestion.category', 'duplicateOf', 'duplicatedBy', 'attachments.uploader']);

        return view('tickets.show', [
            'ticket' => $ticket,
            // Used by the triage form, shown to technicians only.
            'categories' => Category::query()->active()->orderBy('name')->get(),
            'priorities' => TicketPriority::cases(),
            // The technicians a member of the support staff can give this ticket to.
            'technicians' => $request->user()->can('assignTo', $ticket)
                ? User::query()->where('role', UserRole::Technician)->where('is_active', true)->whereKeyNot($ticket->assignee_id ?? 0)->orderBy('name')->get()
                : collect(),
        ]);
    }
}
