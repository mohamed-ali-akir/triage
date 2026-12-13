// Checks the dependency rule of the hexagonal architecture: every module of the package that a
// target imports must be a dependency declared by that target in Package.swift.
// The compiler alone lets a target import a module it only reaches through another dependency.
//
// Run it from ios/TriageKit:  swift ../scripts/check-architecture.swift
import Foundation

struct AnyKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }

    init?(stringValue: String) {
        self.stringValue = stringValue
    }

    init?(intValue: Int) {
        return nil
    }
}

/// One dependency of a target, as written by "swift package dump-package":
/// {"byName": ["Name", null]}, {"target": ["Name", null]} or {"product": ["Name", "package", ...]}.
struct Dependency: Decodable {
    let name: String?

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: AnyKey.self)
        var found: String?

        for key in container.allKeys {
            var values = try container.nestedUnkeyedContainer(forKey: key)
            found = try? values.decode(String.self)
        }

        name = found
    }
}

struct Target: Decodable {
    let name: String
    let type: String
    let path: String?
    let dependencies: [Dependency]
}

struct Manifest: Decodable {
    let targets: [Target]
}

struct CommandFailed: Error {}

func manifestOfCurrentPackage() throws -> Manifest {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = ["swift", "package", "dump-package"]
    let output = Pipe()
    process.standardOutput = output
    try process.run()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()

    guard process.terminationStatus == 0 else {
        throw CommandFailed()
    }

    return try JSONDecoder().decode(Manifest.self, from: data)
}

/// The module named by an import line, or nil: "import X", "@testable import X", "import struct X.Y".
func importedModule(in line: Substring) -> String? {
    let kinds: Set<String> = ["struct", "class", "enum", "protocol", "typealias", "func", "var", "let", "actor"]
    var words = line.split(whereSeparator: \.isWhitespace).map(String.init).filter { !$0.hasPrefix("@") }

    guard words.first == "import", words.count > 1 else {
        return nil
    }

    words.removeFirst()

    if kinds.contains(words[0]), words.count > 1 {
        words.removeFirst()
    }

    return words[0].split(separator: ".").first.map(String.init)
}

let manifest = try manifestOfCurrentPackage()
let modulesOfPackage = Set(manifest.targets.map(\.name))
var violations: [String] = []

for target in manifest.targets {
    let directory = target.path ?? (target.type == "test" ? "Tests/\(target.name)" : "Sources/\(target.name)")
    let declared = Set(target.dependencies.compactMap(\.name))
    let files = (FileManager.default.subpaths(atPath: directory) ?? []).filter { $0.hasSuffix(".swift") }.sorted()

    for file in files {
        let source = try String(contentsOfFile: "\(directory)/\(file)", encoding: .utf8)
        let lines = source.split(separator: "\n", omittingEmptySubsequences: false)

        for (index, line) in lines.enumerated() {
            guard let module = importedModule(in: line), modulesOfPackage.contains(module) else {
                continue
            }

            if module != target.name && !declared.contains(module) {
                violations.append(
                    "\(directory)/\(file):\(index + 1): \(target.name) imports \(module), "
                        + "which it does not declare in Package.swift"
                )
            }
        }
    }
}

if violations.isEmpty {
    print("Architecture: every import of the package is a declared dependency (\(manifest.targets.count) targets).")
} else {
    for violation in violations {
        print("error: \(violation)")
    }
    exit(1)
}
