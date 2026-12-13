package fr.triage.mobile.ui

import fr.triage.mobile.core.api.Labelled
import fr.triage.mobile.core.api.MessageResponse
import fr.triage.mobile.core.api.TicketResponse
import fr.triage.mobile.core.data.InMemoryTokenStore
import fr.triage.mobile.core.data.TicketRepository
import fr.triage.mobile.ui.ticket.TicketDetailViewModel
import kotlinx.coroutines.CompletableDeferred
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

class TicketDetailViewModelTest {
    @get:Rule
    val mainDispatcher = MainDispatcherRule()

    private val api = FakeTriageApi()
    private val tokens = InMemoryTokenStore("12|abc")
    private val resolved = Labelled("resolved", "Résolu")

    private fun viewModel() = TicketDetailViewModel(ticketId = 7, ticketRepository = TicketRepository(api, tokens))

    @Test
    fun `the ticket is read when the screen opens`() {
        api.ticketAnswer = { id -> TicketResponse(ticket(id, allowedStatuses = listOf(resolved))) }

        val state = viewModel().state.value

        assertEquals(7, state.ticket?.id)
        assertEquals(listOf("resolved"), state.ticket?.allowedStatuses?.map { it.value })
        assertFalse(state.isLoading)
    }

    @Test
    fun `an older reading that answers last does not overwrite the newer one`() {
        val firstAnswer = CompletableDeferred<TicketResponse>()
        api.ticketAnswer = { firstAnswer.await() }
        val viewModel = viewModel()

        api.ticketAnswer = { id -> TicketResponse(ticket(id, allowedStatuses = listOf(resolved))) }
        viewModel.load()
        firstAnswer.complete(TicketResponse(ticket(7)))

        val state = viewModel.state.value
        assertEquals(listOf("resolved"), state.ticket?.allowedStatuses?.map { it.value })
        assertFalse(state.isLoading)
    }

    @Test
    fun `an unknown ticket gives the message of the client`() {
        api.ticketAnswer = { throw httpError(404) }

        val state = viewModel().state.value

        assertNull(state.ticket)
        assertEquals("Ce ticket est introuvable.", state.error)
    }

    @Test
    fun `a status change is sent, then the ticket is read again`() {
        api.ticketAnswer = { id -> TicketResponse(ticket(id, allowedStatuses = listOf(resolved))) }
        api.statusAnswer = { id, _ -> TicketResponse(ticket(id)) }
        val viewModel = viewModel()

        viewModel.changeStatus("resolved")

        assertEquals("resolved", api.statusRequests.single().status)
        assertEquals("The allowed actions depend on the new status", 2, api.ticketCalls)
        assertFalse(viewModel.state.value.isWorking)
    }

    @Test
    fun `a refused status change shows why and keeps the ticket`() {
        api.ticketAnswer = { id -> TicketResponse(ticket(id, allowedStatuses = listOf(resolved))) }
        api.statusAnswer = { _, _ -> throw httpError(422, """{"message":"Ce changement n'est pas permis."}""") }
        val viewModel = viewModel()

        viewModel.changeStatus("resolved")

        val state = viewModel.state.value
        assertEquals("Ce changement n'est pas permis.", state.error)
        assertEquals(7, state.ticket?.id)
        assertFalse(state.isWorking)
    }

    @Test
    fun `an empty message is not sent`() {
        api.ticketAnswer = { id -> TicketResponse(ticket(id)) }
        val viewModel = viewModel()

        viewModel.onDraftChange("   ")
        viewModel.sendMessage()

        assertTrue(api.messageRequests.isEmpty())
    }

    @Test
    fun `a sent internal note empties the form and reloads the thread`() {
        api.ticketAnswer = { id -> TicketResponse(ticket(id)) }
        api.messageAnswer = { _, body -> MessageResponse(message(99, body.body, body.isInternal)) }
        val viewModel = viewModel()

        viewModel.onDraftChange(" Redémarrer le poste ")
        viewModel.onInternalChange(true)
        viewModel.sendMessage()

        val request = api.messageRequests.single()
        assertEquals("Redémarrer le poste", request.body)
        assertTrue(request.isInternal)

        val state = viewModel.state.value
        assertEquals("", state.draft)
        assertFalse(state.isInternal)
        assertEquals(2, api.ticketCalls)
    }

    @Test
    fun `an expired session sends back to the login screen`() {
        api.ticketAnswer = { throw httpError(401) }

        val state = viewModel().state.value

        assertTrue(state.sessionExpired)
        assertNull(tokens.token())
    }
}
