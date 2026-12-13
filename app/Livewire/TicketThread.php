<?php

namespace App\Livewire;

use App\Actions\Tickets\PostTicketMessage;
use App\Exceptions\DemoReadOnlyException;
use App\Models\AiSuggestion;
use App\Models\Ticket;
use App\Models\TicketMessage;
use App\Models\User;
use App\Services\Demo\DemoMode;
use Illuminate\Contracts\View\View;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\RateLimiter;
use Livewire\Attributes\Locked;
use Livewire\Attributes\Validate;
use Livewire\Component;

/**
 * The discussion thread of a ticket: lists the messages and posts new ones
 * without reloading the page.
 */
class TicketThread extends Component
{
    // Messages shown when the page opens, and added by each "Afficher les messages précédents".
    private const MESSAGES_PER_STEP = 50;

    // Locked: the browser cannot swap this ticket for another one.
    #[Locked]
    public Ticket $ticket;

    #[Validate('required|string|min:2|max:5000')]
    public string $body = '';

    public bool $isInternal = false;

    // How many messages are shown, the latest ones. Locked: only showEarlier() raises it,
    // the browser cannot ask for the whole thread at once.
    #[Locked]
    public int $shown = self::MESSAGES_PER_STEP;

    public function mount(Ticket $ticket): void
    {
        $this->authorize('view', $ticket);

        $this->ticket = $ticket;
    }

    public function post(PostTicketMessage $postTicketMessage): void
    {
        // Livewire actions are HTTP requests like any other: authorize every one of them.
        $this->authorize($this->isInternal ? 'writeInternalNote' : 'reply', $this->ticket);

        $this->validate();

        // The database of the public demo refuses the write anyway (ReadOnlyGuard): say it kindly.
        if (DemoMode::enabled()) {
            $this->addError('body', DemoReadOnlyException::MESSAGE);

            return;
        }

        // One account cannot flood a thread, nor the mailbox of the other party.
        $limiterKey = 'ticket-message|'.$this->currentUser()->id;

        if (RateLimiter::tooManyAttempts($limiterKey, (int) config('security.limits.messages_per_minute'))) {
            $this->addError('body', 'Vous envoyez beaucoup de messages. Patientez une minute.');

            return;
        }

        RateLimiter::hit($limiterKey, 60);

        $statusBefore = $this->ticket->status;

        $postTicketMessage->handle($this->ticket, $this->currentUser(), $this->body, $this->isInternal);

        $this->reset('body', 'isInternal');

        // The status badge and the action buttons live outside this component:
        // reload the page when the message changed the status.
        if ($this->ticket->status !== $statusBefore) {
            $this->redirectRoute('tickets.show', $this->ticket);
        }
    }

    /**
     * Copy the draft of the AI into the message box. Nothing is sent:
     * the technician reads it, edits it, then presses "Envoyer".
     */
    public function useSuggestedReply(): void
    {
        $this->authorize('reply', $this->ticket);

        $suggestion = $this->suggestedReply();

        if ($suggestion !== null) {
            $this->body = (string) $suggestion->reply;
            $this->isInternal = false;
        }
    }

    /**
     * Show one more step of older messages.
     */
    public function showEarlier(): void
    {
        $this->authorize('view', $this->ticket);

        $this->shown += self::MESSAGES_PER_STEP;
    }

    public function render(): View
    {
        // Checked at every refresh, not only when the page was opened:
        // a right that was withdrawn stops showing the thread at once.
        $this->authorize('view', $this->ticket);

        $visible = TicketMessage::query()->whereBelongsTo($this->ticket)->visibleTo($this->currentUser());

        // The page refreshes every 15 seconds: only the latest messages are read each time,
        // not a thread of several hundred messages.
        $messages = (clone $visible)
            ->with('author')
            ->latest('created_at')
            ->latest('id')
            ->limit($this->shown)
            ->get()
            ->reverse()
            ->values();

        return view('livewire.ticket-thread', [
            'suggestion' => $this->suggestedReply(),
            'messages' => $messages,
            'earlierCount' => max(0, $visible->count() - $messages->count()),
        ]);
    }

    /**
     * The latest suggestion of the AI, for technicians only: the requester never sees a draft.
     */
    private function suggestedReply(): ?AiSuggestion
    {
        if (! $this->currentUser()->isTechnician()) {
            return null;
        }

        return $this->ticket->latestSuggestion()->with('articles')->first();
    }

    private function currentUser(): User
    {
        /** @var User $user */
        $user = Auth::user();

        return $user;
    }
}
