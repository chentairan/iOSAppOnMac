import Foundation

struct CommandResult {
    let exitCode: Int32
    let stdout: String
    let stderr: String
}

private final class LockedBuffers: @unchecked Sendable {
    private let lock = NSLock()
    private var outData = Data()
    private var errData = Data()

    func appendOut(_ data: Data) {
        lock.lock()
        outData.append(data)
        lock.unlock()
    }

    func appendErr(_ data: Data) {
        lock.lock()
        errData.append(data)
        lock.unlock()
    }

    func finish(remainingOut: Data, remainingErr: Data) -> (String, String) {
        lock.lock()
        if !remainingOut.isEmpty { outData.append(remainingOut) }
        if !remainingErr.isEmpty { errData.append(remainingErr) }
        let outStr = String(data: outData, encoding: .utf8) ?? ""
        let errStr = String(data: errData, encoding: .utf8) ?? ""
        lock.unlock()
        return (outStr, errStr)
    }
}

final class ProcessRunner: @unchecked Sendable {
    private let lock = NSLock()
    private var currentProcess: Process?

    func cancelCurrent() {
        lock.lock()
        let proc = currentProcess
        lock.unlock()
        if let proc = proc, proc.isRunning {
            proc.terminate()
        }
    }

    func run(
        executable: String,
        arguments: [String],
        environment: [String: String]? = nil,
        workingDirectory: URL? = nil,
        onOutput: (@Sendable (String) -> Void)? = nil
    ) async throws -> CommandResult {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            if let workingDirectory = workingDirectory {
                process.currentDirectoryURL = workingDirectory
            }

            var env = ProcessInfo.processInfo.environment
            let extraPaths = [
                "\(NSHomeDirectory())/.local/bin",
                "/opt/homebrew/bin",
                "/usr/local/bin",
                "/usr/bin",
                "/bin",
                "/usr/sbin",
                "/sbin"
            ]
            let existingPath = env["PATH"] ?? ""
            env["PATH"] = (extraPaths + [existingPath]).joined(separator: ":")
            if let custom = environment {
                for (k, v) in custom {
                    env[k] = v
                }
            }
            process.environment = env

            let outPipe = Pipe()
            let errPipe = Pipe()
            process.standardOutput = outPipe
            process.standardError = errPipe

            let buffers = LockedBuffers()

            outPipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if data.isEmpty { return }
                buffers.appendOut(data)
                if let str = String(data: data, encoding: .utf8), !str.isEmpty {
                    onOutput?(str)
                }
            }

            errPipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if data.isEmpty { return }
                buffers.appendErr(data)
                if let str = String(data: data, encoding: .utf8), !str.isEmpty {
                    onOutput?(str)
                }
            }

            process.terminationHandler = { proc in
                outPipe.fileHandleForReading.readabilityHandler = nil
                errPipe.fileHandleForReading.readabilityHandler = nil

                let remainingOut = outPipe.fileHandleForReading.readDataToEndOfFile()
                let remainingErr = errPipe.fileHandleForReading.readDataToEndOfFile()
                let (stdoutStr, stderrStr) = buffers.finish(remainingOut: remainingOut, remainingErr: remainingErr)

                self.lock.lock()
                if self.currentProcess === proc {
                    self.currentProcess = nil
                }
                self.lock.unlock()

                continuation.resume(returning: CommandResult(
                    exitCode: proc.terminationStatus,
                    stdout: stdoutStr,
                    stderr: stderrStr
                ))
            }

            do {
                self.lock.lock()
                self.currentProcess = process
                self.lock.unlock()
                try process.run()
            } catch {
                self.lock.lock()
                self.currentProcess = nil
                self.lock.unlock()
                continuation.resume(throwing: error)
            }
        }
    }

    func runWithAdminPrivileges(shellCommand: String) async throws -> CommandResult {
        let escaped = shellCommand
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let script = "do shell script \"\(escaped)\" with administrator privileges"
        return try await run(executable: "/usr/bin/osascript", arguments: ["-e", script])
    }
}

func shellQuote(_ value: String) -> String {
    "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
}
