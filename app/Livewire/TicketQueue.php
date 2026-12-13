<?php

namespace App\Livewire;

use App\Enums\TicketPriority;
use App\Enums\TicketStatus;
use App\Models\Category;
use App\Models\Ticket;
use App\Support\Like;
use Illuminate\Contracts\View\View;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Str;
use Livewire\Attributes\Url;
use Livewire\Component;
use Livewire\WithPagination;

/**
 * The technician queue: the list of tickets with live filters.
 * The filters are kept in the URL, so a filtered view can be bookmarked or shared.
 */
class TicketQueue extends Component
{
    use WithPagination;

    private const MAX_SEARCH_LENGTH = 150;

    #[Url]
    public string $search = '';

    // Empty means "every ticket that is not closed".
    #[Url]
    public string $status = '';

    #[Url]
    public string $category = '';

    #[Url]
    public string $priority = '';

    // "all", "mine" or "unassigned".
    #[Url]
    public string $scope = 'all';

    public function mount(): void
    {
        $this->authorize('view-queue');
    }

    /**
     * Go back to the first page whenever a filter changes.
     */
    public function updated(): void
    {
        $this->resetPage();
    }

    public function resetFilters(): void
    {
        $this->reset('search', 'status', 'category', 'priority', 'scope');
        $this->resetPage();
    }

    public function render(): View
    {
        // Checked at every refresh, not only when the page was opened: a technician
        // whose role was withdrawn stops seeing the queue at once.
        $this->authorize('view-queue');

        return view('livewire.ticket-queue', [
            'tickets' => $this->query()->paginate(15),
            'statuses' => TicketStatus::cases(),
            'priorities' => TicketPriority::cases(),
            'categories' => Category::query()->orderBy('name')->get(),
        ]);
    }

    /**
     * Filter values come from the browser: unknown values are ignored
     * (tryFrom) instead of being trusted.
     *
     * @return Builder<Ticket>
     */
    private function query(): Builder
    {
        $status = TicketStatus::tryFrom($this->status);
        $priority = TicketPriority::tryFrom($this->priority);
        // A title holds 150 characters at most: a longer search text is cut, whatever the URL says.
        $search = Str::limit(trim($this->search), self::MAX_SEARCH_LENGTH, '');

        return Ticket::query()
            ->with(['requester', 'assignee', 'category', 'pendingSuggestion'])
            ->inStatusOrNotClosed($status)
            ->when($priority !== null, fn (Builder $query) => $query->where('priority', $priority))
            ->when($this->category !== '', fn (Builder $query) => $query->where('category_id', (int) $this->category))
            ->when($this->scope === 'mine', fn (Builder $query) => $query->where('assignee_id', Auth::id()))
            ->when($this->scope === 'unassigned', fn (Builder $query) => $query->whereNull('assignee_id'))
            ->when($search !== '', fn (Builder $query) => Like::contains($query, 'title', $search))
            ->orderByUrgency();
    }
}
