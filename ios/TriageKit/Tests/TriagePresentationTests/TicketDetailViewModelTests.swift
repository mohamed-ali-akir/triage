import Testing
import TriageApplication
import TriageDomain
import TriagePresentation
import TriageTestSupport

@Suite("Ticket detail")
@MainActor
struct TicketDetailViewModelTests {
    /// A model whose ticket is already on screen.
    private func loadedModel(_ context: TicketContext, _ detail: TicketDetail) async -> TicketDetailViewModel {
        await context.gateway.willReturnTicket(.success(detail))
        let model = context.detailModel()
        await model.load()
        return model
    }

    @Test("The ticket is loading, then shown with what the technician may do")
    func loads() async {
        let context = TicketContext()
        await context.gateway.willReturnTicket(.success(Samples.detail()))
        let model = context.detailModel()

        #expect(model.phase == .loading)
        #expect(!model.canReply)

        await model.load()

        #expect(model.phase == .loaded(Samples.detail()))
        #expect(model.detail == Samples.detail())
        #expect(model.canReply)
        #expect(model.canWriteInternalNote)
        #expect(await context.gateway.calls == [.ticket(id: 7, token: context.token)])
    }

    @Test("A ticket closed to messages allows neither an answer nor a note")
    func cannotReply() async {
        let context = TicketContext()
        let model = await loadedModel(context, Samples.detail(canReply: false))
        model.draft = "Je regarde."

        await model.send()

        #expect(!model.canReply)
        #expect(!model.canWriteInternalNote)
        #expect(await context.gateway.calls.count == 1)
    }

    @Test("A ticket that cannot be loaded shows the error")
    func failure() async {
        let context = TicketContext()
        let refusal = TriageError.forbidden(message: "Ce ticket n'est pas assigné à ce technicien.")
        await context.gateway.willReturnTicket(.failure(refusal))
        let model = context.detailModel()

        await model.load()

        #expect(model.phase == .failed(.forbidden(message: "Ce ticket n'est pas assigné à ce technicien.")))
        #expect(context.expiry.count == 0)
    }

    @Test("An expired session is reported, not shown as an error")
    func sessionExpired() async {
        let context = TicketContext()
        await context.gateway.willReturnTicket(.failure(.sessionExpired))
        let model = context.detailModel()

        await model.load()

        #expect(context.expiry.count == 1)
        #expect(model.phase == .loading)
    }

    @Test("A status change reloads the ticket: the statuses allowed next come from the server")
    func changeStatus() async {
        let context = TicketContext()
        let after = Samples.detail(allowedStatuses: [Samples.inProgress])
        await context.gateway.willReturnTicket(.success(Samples.detail()), .success(after))
        await context.gateway.willReturnStatusChange(.success(Samples.ticket()))
        let model = context.detailModel()
        await model.load()

        await model.changeStatus(to: Samples.resolved)

        #expect(model.phase == .loaded(after))
        #expect(!model.isChangingStatus)
        #expect(model.actionError == nil)
        #expect(
            await context.gateway.calls == [
                .ticket(id: 7, token: context.token),
                .changeStatus(ticketID: 7, status: "resolved", token: context.token),
                .ticket(id: 7, token: context.token),
            ]
        )
    }

    @Test("A refused status change is shown beside the ticket, which stays on screen")
    func refusedStatusChange() async {
        let context = TicketContext()
        let message = "Transition interdite : « Assigné » vers « Résolu »."
        await context.gateway.willReturnStatusChange(.failure(.invalid(message: message, fieldErrors: [:])))
        let model = await loadedModel(context, Samples.detail())

        await model.changeStatus(to: Samples.resolved)

        #expect(model.phase == .loaded(Samples.detail()))
        #expect(model.actionError == .invalid(message: message, fieldErrors: [:]))
        #expect(!model.isChangingStatus)
        #expect(await context.gateway.calls.count == 2)
    }

    @Test("A sent message empties the draft, resets the note switch and reloads the thread")
    func send() async {
        let context = TicketContext()
        await context.gateway.willReturnMessage(.success(Samples.message(isInternal: true)))
        let model = await loadedModel(context, Samples.detail())
        model.draft = "  Je regarde.  "
        model.isInternal = true

        await model.send()

        #expect(model.draft.isEmpty)
        #expect(!model.isInternal)
        #expect(!model.isSending)
        #expect(model.actionError == nil)
        #expect(
            await context.gateway.calls == [
                .ticket(id: 7, token: context.token),
                .postMessage(ticketID: 7, body: "Je regarde.", isInternal: true, token: context.token),
                .ticket(id: 7, token: context.token),
            ]
        )
    }

    @Test("A message refused by the server keeps the draft")
    func sendFailure() async {
        let context = TicketContext()
        await context.gateway.willReturnMessage(.failure(.forbidden(message: "Le ticket est clos.")))
        let model = await loadedModel(context, Samples.detail())
        model.draft = "Merci."
        model.isInternal = true

        await model.send()

        #expect(model.draft == "Merci.")
        #expect(model.isInternal)
        #expect(model.actionError == .forbidden(message: "Le ticket est clos."))
        #expect(model.phase == .loaded(Samples.detail()))
        #expect(!model.isSending)
    }

    @Test("A message that breaks the rules is refused without any request, and kept")
    func rejectedLocally() async {
        let context = TicketContext()
        let model = await loadedModel(context, Samples.detail())
        model.draft = "a"

        await model.send()

        #expect(model.draft == "a")
        #expect(model.actionError == .rejected(.messageTooShort(minimum: MessageRules.minimumLength)))
        #expect(await context.gateway.calls.count == 1)

        model.draft = "ab"

        #expect(model.actionError == nil)
    }

    @Test("A second send during the first one is ignored")
    func noDoubleSend() async {
        let context = TicketContext()
        await context.gateway.willReturnMessage(.success(Samples.message()))
        let model = await loadedModel(context, Samples.detail())
        model.draft = "Je regarde."
        await context.gateway.gate.close()

        let first = Task { await model.send() }
        await waitUntil { model.isSending }
        await model.send()
        await context.gateway.gate.open()
        await first.value

        #expect(
            await context.gateway.calls == [
                .ticket(id: 7, token: context.token),
                .postMessage(ticketID: 7, body: "Je regarde.", isInternal: false, token: context.token),
                .ticket(id: 7, token: context.token),
            ]
        )
        #expect(model.draft.isEmpty)
    }

    @Test("A session that expires while sending is reported and the draft is kept")
    func sendWithExpiredSession() async {
        let context = TicketContext()
        await context.gateway.willReturnMessage(.failure(.sessionExpired))
        let model = await loadedModel(context, Samples.detail())
        model.draft = "Je regarde."

        await model.send()

        #expect(context.expiry.count == 1)
        #expect(model.actionError == nil)
        #expect(model.draft == "Je regarde.")
    }

    @Test("An unreachable server is shown when the ticket cannot be loaded")
    func offline() async {
        let context = TicketContext()
        await context.gateway.willReturnTicket(.failure(.offline))
        let model = context.detailModel()

        await model.load()

        #expect(model.phase == .failed(.offline))
    }

    @Test("A reload that works again removes the error of the one that failed")
    func reloadClearsTheError() async {
        let context = TicketContext()
        await context.gateway.willReturnTicket(
            .success(Samples.detail()),
            .failure(.offline),
            .success(Samples.detail())
        )
        let model = context.detailModel()
        await model.load()

        await model.load()

        #expect(model.phase == .loaded(Samples.detail()))
        #expect(model.actionError == .offline)

        await model.load()

        #expect(model.actionError == nil)
    }

    @Test("The new status is shown even if the reload fails, with no transition from the old one")
    func statusKeptWhenReloadFails() async {
        let context = TicketContext()
        await context.gateway.willReturnTicket(
            .success(Samples.detail(earlierMessagesCount: 47)),
            .failure(.offline)
        )
        let resolved = TicketSummary(
            id: 7,
            title: Samples.ticket().title,
            status: Samples.resolved,
            priority: Samples.high,
            category: nil,
            requester: Samples.requester,
            assignee: nil,
            isLate: false,
            resolveDeadline: nil,
            createdAt: Samples.now,
            updatedAt: Samples.now
        )
        await context.gateway.willReturnStatusChange(.success(resolved))
        let model = context.detailModel()
        await model.load()

        await model.changeStatus(to: Samples.resolved)

        #expect(model.detail?.summary.status == Samples.resolved)
        #expect(model.detail?.allowedStatuses.isEmpty == true)
        #expect(model.detail?.earlierMessagesCount == 47)
        #expect(model.actionError == .offline)
    }

    @Test("A sent message is in the thread even if the reload fails: it is not sent twice")
    func messageKeptWhenReloadFails() async {
        let context = TicketContext()
        await context.gateway.willReturnTicket(
            .success(Samples.detail(earlierMessagesCount: 47)),
            .failure(.offline)
        )
        await context.gateway.willReturnMessage(.success(Samples.message(id: 99, body: "Nouveau message")))
        let model = context.detailModel()
        await model.load()
        model.draft = "Nouveau message"

        await model.send()

        #expect(model.detail?.messages.last?.id == 99)
        #expect(model.detail?.messages.count == 3)
        #expect(model.detail?.earlierMessagesCount == 47)
        #expect(model.draft.isEmpty)
    }

    @Test(
        "A draft made only of spaces or line breaks cannot be sent",
        arguments: [
            "",
            "   ",
            "\n\t ",
        ]
    )
    func blankDraftCannotBeSent(draft: String) async {
        let context = TicketContext()
        let model = await loadedModel(context, Samples.detail())

        model.draft = draft

        #expect(!model.canSend)
    }

    @Test("A draft with text can be sent; a too short one is explained by the error on sending")
    func draftWithTextCanBeSent() async {
        let context = TicketContext()
        let model = await loadedModel(context, Samples.detail())

        model.draft = " a "

        #expect(model.canSend)
    }

    @Test("Nothing can be sent on a ticket closed to messages")
    func cannotSendWithoutReply() async {
        let context = TicketContext()
        let model = await loadedModel(context, Samples.detail(canReply: false))

        model.draft = "Je regarde."

        #expect(!model.canSend)
    }

    @Test("What is typed while the message is being sent is kept")
    func draftTypedDuringSend() async {
        let context = TicketContext()
        await context.gateway.willReturnMessage(.success(Samples.message()))
        let model = await loadedModel(context, Samples.detail())
        model.draft = "Je regarde."
        await context.gateway.gate.close()

        let sending = Task { await model.send() }
        await waitUntil { model.isSending }
        model.draft = "Autre chose"
        await context.gateway.gate.open()
        await sending.value

        #expect(model.draft == "Autre chose")
    }

    @Test("One action at a time: a status change blocks a second one and a message")
    func oneActionAtATime() async {
        let context = TicketContext()
        await context.gateway.willReturnStatusChange(.success(Samples.ticket()))
        await context.gateway.willReturnMessage(.success(Samples.message()))
        let model = await loadedModel(context, Samples.detail())
        model.draft = "Je regarde."
        await context.gateway.gate.close()

        let first = Task { await model.changeStatus(to: Samples.resolved) }
        await waitUntil { model.isChangingStatus }
        await model.changeStatus(to: Samples.waitingUser)
        await model.send()
        await context.gateway.gate.open()
        await first.value

        #expect(
            await context.gateway.calls == [
                .ticket(id: 7, token: context.token),
                .changeStatus(ticketID: 7, status: "resolved", token: context.token),
                .ticket(id: 7, token: context.token),
            ]
        )
        #expect(model.draft == "Je regarde.")
    }
}
