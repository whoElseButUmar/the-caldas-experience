import Foundation

@main
struct SessionChecks {
    @MainActor static func main() async throws {
        let args = CommandLine.arguments
        if args.count > 1 {
            let owner = try PetSession(directory: URL(fileURLWithPath: args[1]))
            let claimed = try await owner.claim(replacing: args.contains("--caldas-update")) {}
            if !claimed { exit(2) }
            withExtendedLifetime(owner) {
                FileHandle.standardOutput.write(Data([1]))
                _ = FileHandle.standardInput.readData(ofLength: 1)
            }
            return
        }

        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        func launch(replacement: Bool = false) throws -> Process {
            let child = Process()
            child.executableURL = URL(fileURLWithPath: args[0])
            child.arguments = [folder.path] + (replacement ? ["--caldas-update"] : [])
            child.standardInput = Pipe()
            child.standardOutput = Pipe()
            try child.run()
            return child
        }
        func stop(_ child: Process) {
            (child.standardInput as? Pipe)?.fileHandleForWriting.closeFile()
            child.waitUntilExit()
        }
        func ready(_ child: Process) async {
            let input = (child.standardOutput as! Pipe).fileHandleForReading
            let data = await Task.detached { input.readData(ofLength: 1) }.value
            precondition(data == Data([1]))
        }

        var reopened = false
        var primary: PetSession? = try PetSession(directory: folder)
        let first = try await primary!.claim(replacing: false) { reopened = true }
        precondition(first)
        let duplicates = try (0..<6).map { _ in try launch() }
        for child in duplicates {
            stop(child)
            precondition(child.terminationStatus == 2, "Duplicate claimed the session")
        }
        for _ in 0..<100 where !reopened { try await Task.sleep(nanoseconds: 10_000_000) }
        precondition(reopened, "No reopen request reached the original process")

        let update = try launch(replacement: true)
        try await Task.sleep(nanoseconds: 1_200_000_000)
        precondition(update.isRunning, "Update quit before handoff")
        primary = nil
        await ready(update)
        let duplicate = try launch()
        stop(duplicate)
        precondition(duplicate.terminationStatus == 2)
        update.terminate()
        update.waitUntilExit()
        let recovered = try launch()
        await ready(recovered)
        stop(recovered)
        precondition(recovered.terminationStatus == 0)
        print("Passed simultaneous launches, reopen, updater handoff and recovery after termination")
    }
}
