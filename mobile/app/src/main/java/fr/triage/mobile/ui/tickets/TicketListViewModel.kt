package fr.triage.mobile.ui.tickets

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import fr.triage.mobile.core.api.TicketDto
import fr.triage.mobile.core.data.ApiFailure
import fr.triage.mobile.core.data.ApiResult
import fr.triage.mobile.core.data.AuthRepository
import fr.triage.mobile.core.data.TicketRepository
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

data class TicketListUiState(
    val tickets: List<TicketDto> = emptyList(),
    val isLoading: Boolean = true,
    val error: String? = null,
    // The API answers 20 tickets per page: the last page read, and the number of pages.
    val page: Int = 0,
    val lastPage: Int = 1,
    val total: Int = 0,
    // The next page is being read.
    val isLoadingMore: Boolean = false,
    // The token is no longer accepted, or the user logged out: go back to the login screen.
    val loggedOut: Boolean = false,
) {
    val hasMore: Boolean get() = page in 1 until lastPage
}

class TicketListViewModel(
    private val ticketRepository: TicketRepository,
    private val authRepository: AuthRepository,
) : ViewModel() {
    private val _state = MutableStateFlow(TicketListUiState())
    val state: StateFlow<TicketListUiState> = _state.asStateFlow()

    // The page being read: a refresh cancels it, so that an old page is never added to a new list.
    private var loading: Job? = null

    init {
        refresh()
    }

    /** Read the first page again, and forget the pages read so far. */
    fun refresh() {
        loading?.cancel()
        _state.update { it.copy(isLoading = true, isLoadingMore = false, error = null) }

        loading = viewModelScope.launch {
            val result = ticketRepository.assignedTickets(page = 1)

            _state.update { state ->
                when (result) {
                    is ApiResult.Success -> state.copy(
                        isLoading = false,
                        tickets = result.value.data,
                        page = result.value.meta.currentPage,
                        lastPage = result.value.meta.lastPage,
                        total = result.value.meta.total,
                    )

                    is ApiResult.Failure -> state.failed(result.failure).copy(isLoading = false)
                }
            }
        }
    }

    /** Add the next page at the end of the list. */
    fun loadMore() {
        val current = _state.value

        if (!current.hasMore || current.isLoading || current.isLoadingMore) {
            return
        }

        _state.update { it.copy(isLoadingMore = true, error = null) }

        loading = viewModelScope.launch {
            val result = ticketRepository.assignedTickets(page = current.page + 1)

            _state.update { state ->
                when (result) {
                    // A ticket can move from one page to the next between two calls (the list is
                    // sorted by urgency): it is kept once, the list cannot show the same key twice.
                    is ApiResult.Success -> state.copy(
                        isLoadingMore = false,
                        tickets = (state.tickets + result.value.data).distinctBy { it.id },
                        page = result.value.meta.currentPage,
                        lastPage = result.value.meta.lastPage,
                        total = result.value.meta.total,
                    )

                    is ApiResult.Failure -> state.failed(result.failure).copy(isLoadingMore = false)
                }
            }
        }
    }

    fun logout() {
        // A page still being read would fill the list again, or report an error, after logging out.
        loading?.cancel()

        viewModelScope.launch {
            authRepository.logout()
            _state.update { it.copy(loggedOut = true) }
        }
    }

    private fun TicketListUiState.failed(failure: ApiFailure): TicketListUiState =
        copy(error = failure.message, loggedOut = failure is ApiFailure.Unauthorized)
}
