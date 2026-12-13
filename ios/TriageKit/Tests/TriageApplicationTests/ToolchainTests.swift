import Testing

@testable import TriageApplication

/// Checks that asynchronous code and actors run under the test runner of this platform.
@Suite("Toolchain")
struct ToolchainTests {
    private actor Counter {
        private(set) var value = 0

        func increment() {
            value += 1
        }
    }

    @Test("An actor serialises concurrent calls")
    func actorsSerialiseCalls() async {
        let counter = Counter()

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<100 {
                group.addTask {
                    await counter.increment()
                }
            }
        }

        #expect(await counter.value == 100)
    }
}
