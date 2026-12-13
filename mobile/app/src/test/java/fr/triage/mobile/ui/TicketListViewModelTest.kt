package fr.triage.mobile.ui

import fr.triage.mobile.core.api.TicketListResponse
import fr.triage.mobile.core.data.AuthRepository
import fr.triage.mobile.core.data.InMemoryTokenStore
import fr.triage.mobile.core.data.TicketRepository
import fr.triage.mobile.ui.tickets.TicketListViewModel
import kotlinx.coroutines.CompletableDeferred
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

class TicketListViewModelTest {
    @get:Rule
    val mainDispatcher = MainDispatcherRule()

    private val api = FakeTriageApi()
    private val tokens = InMemoryTokenStore("12|abc")

    private fun viewModel() = TicketListViewModel(TicketRepository(api, tokens), AuthRepository(api, tokens))

    @Test
    fun `the first page is read when the screen opens`() {
        api.ticketsAnswer = { ticketPage(current = 1, last = 1, total = 3, ids = 1..3) }

        val state = viewModel().state.value

        assertEquals(listOf(1), api.requestedPages)
        assertEquals(listOf(1, 2, 3), state.tickets.map { it.id })
        assertFalse(state.isLoading)
        assertFalse(state.hasMore)
    }

    @Test
    fun `the next pages are added at the end of the list`() {
        api.ticketsAnswer = { number ->
            when (number) {
                1 -> ticketPage(current = 1, last = 3, total = 45, ids = 1..20)
                2 -> ticketPage(current = 2, last = 3, total = 45, ids = 21..40)
                else -> ticketPage(current = 3, last = 3, total = 45, ids = 41..45)
            }
        }
        val viewModel = viewModel()
        assertTrue(viewModel.state.value.hasMore)

        viewModel.loadMore()
        viewModel.loadMore()

        val state = viewModel.state.value
        assertEquals(listOf(1, 2, 3), api.requestedPages)
        assertEquals((1..45).toList(), state.tickets.map { it.id })
        assertEquals(45, state.total)
        assertFalse(state.hasMore)
    }

    @Test
    fun `nothing is read after the last page`() {
        api.ticketsAnswer = { ticketPage(current = 1, last = 1, total = 2, ids = 1..2) }
        val viewModel = viewModel()

        viewModel.loadMore()

        assertEquals(listOf(1), api.requestedPages)
    }

    @Test
    fun `a ticket that moved to the next page is shown once`() {
        // Ticket 20 became less urgent between the two calls: page 2 starts with it.
        api.ticketsAnswer = { number ->
            if (number == 1) ticketPage(current = 1, last = 2, total = 40, ids = 1..20) else ticketPage(current = 2, last = 2, total = 40, ids = 20..39)
        }
        val viewModel = viewModel()

        viewModel.loadMore()

        val ids = viewModel.state.value.tickets.map { it.id }
        assertEquals(ids.distinct(), ids)
        assertEquals(39, ids.size)
    }

    @Test
    fun `a second tap while a page is read asks for it once`() {
        val second = CompletableDeferred<TicketListResponse>()
        api.ticketsAnswer = { number -> if (number == 1) ticketPage(current = 1, last = 2, total = 25, ids = 1..20) else second.await() }
        val viewModel = viewModel()

        viewModel.loadMore()
        assertTrue(viewModel.state.value.isLoadingMore)
        viewModel.loadMore()
        second.complete(ticketPage(current = 2, last = 2, total = 25, ids = 21..25))

        assertEquals(listOf(1, 2), api.requestedPages)
        assertFalse(viewModel.state.value.isLoadingMore)
    }

    @Test
    fun `refreshing goes back to the first page`() {
        api.ticketsAnswer = { number ->
            if (number == 1) ticketPage(current = 1, last = 2, total = 25, ids = 1..20) else ticketPage(current = 2, last = 2, total = 25, ids = 21..25)
        }
        val viewModel = viewModel()
        viewModel.loadMore()
        assertEquals(25, viewModel.state.value.tickets.size)

        viewModel.refresh()

        assertEquals(listOf(1, 2, 1), api.requestedPages)
        assertEquals(20, viewModel.state.value.tickets.size)
        assertTrue(viewModel.state.value.hasMore)
    }

    @Test
    fun `a page that fails keeps the list and can be asked again`() {
        var failNext = true
        api.ticketsAnswer = { number ->
            when {
                number == 1 -> ticketPage(current = 1, last = 2, total = 25, ids = 1..20)
                failNext -> { failNext = false; throw java.io.IOException("unreachable") }
                else -> ticketPage(current = 2, last = 2, total = 25, ids = 21..25)
            }
        }
        val viewModel = viewModel()

        viewModel.loadMore()
        assertEquals(20, viewModel.state.value.tickets.size)
        assertEquals("Impossible de joindre le serveur. Vérifiez votre connexion.", viewModel.state.value.error)
        assertTrue(viewModel.state.value.hasMore)

        viewModel.loadMore()
        assertEquals(25, viewModel.state.value.tickets.size)
        assertNull(viewModel.state.value.error)
    }

    @Test
    fun `a refused token sends back to the login screen`() {
        api.ticketsAnswer = { throw httpError(401, """{"message":"Unauthenticated."}""") }

        val state = viewModel().state.value

        assertTrue(state.loggedOut)
        assertNull("The refused token is forgotten", tokens.token())
    }

    @Test
    fun `logging out revokes the token and leaves the screen`() {
        api.ticketsAnswer = { ticketPage(current = 1, last = 1, total = 0, ids = IntRange.EMPTY) }
        val viewModel = viewModel()

        viewModel.logout()

        assertEquals(1, api.logoutCalls)
        assertTrue(viewModel.state.value.loggedOut)
        assertNull(tokens.token())
    }

    @Test
    fun `logging out stops the page being read`() {
        val first = CompletableDeferred<TicketListResponse>()
        api.ticketsAnswer = { first.await() }
        val viewModel = viewModel()

        viewModel.logout()
        first.complete(ticketPage(current = 1, last = 1, total = 3, ids = 1..3))

        assertTrue(viewModel.state.value.loggedOut)
        assertTrue("No ticket is shown after logging out", viewModel.state.value.tickets.isEmpty())
    }
}
