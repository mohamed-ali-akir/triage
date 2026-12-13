import Observation
import Testing

@testable import TriagePresentation

/// Checks that the Observation framework, used by the view models, works on this platform.
@Suite("Toolchain")
@MainActor
struct ToolchainTests {
    @Observable
    final class Model {
        var value = 0
    }

    final class Flag: @unchecked Sendable {
        var isRaised = false
    }

    @Test("A change of an observed property is reported")
    func observationReportsChanges() {
        let model = Model()
        let flag = Flag()

        withObservationTracking(
            {
                _ = model.value
            },
            onChange: {
                flag.isRaised = true
            }
        )
        model.value = 1

        #expect(flag.isRaised)
    }
}
