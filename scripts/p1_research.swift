#!/usr/bin/env swift

import AppKit
import Darwin
import Foundation

enum Confidence: String {
    case exact
    case inferred
    case weak
    case unknown
}

struct AppMetadata {
    let localizedName: String
    let bundleIdentifier: String?
    let bundleURL: String?
    let executableURL: String?
    let iconToken: String?
}

struct ProcessRecord {
    let pid: pid_t
    let ppid: pid_t
    let uid: uid_t
    let pgid: pid_t
    let sessionID: pid_t
    let startSeconds: UInt64
    let startMicros: UInt64
    let basename: String
    let executablePath: String?
    let cwd: String?
    let argv: [String]?
    let appMetadata: AppMetadata?
    let taskInfo: proc_taskinfo?
    let rusage: rusage_info_current?
}

struct FormulaSample {
    let pid: pid_t
    let stableKey: String
    let taskTicks: Double?
    let rusageTicks: Double?
    let taskScore: Double?
    let rusageScore: Double?
}

struct SampleFrame {
    let timestamp: Date
    let hostTicks: Double
    let processorCount: Int
    let processes: [pid_t: ProcessRecord]
}

struct CpuBenchmarkResult {
    let sampleCount: Int
    let candidateCount: Int
    let taskMicrosPerCall: Double
    let rusageMicrosPerCall: Double
    let taskMisses: Int
    let rusageMisses: Int
    let topOneAgreement: Double
    let topFiveOverlap: Double
    let cpuHogTopHitsTask: Int
    let cpuHogTopHitsRusage: Int
    let memoryHogTopHitsTask: Int
    let memoryHogTopHitsRusage: Int
    let taskNotes: [String]
    let rusageNotes: [String]
    let chosenPath: String
    let knownInaccuracies: [String]
    let topTaskLines: [String]
    let topRusageLines: [String]
}

struct CorpusRow {
    let category: String
    let pid: pid_t
    let stableKey: String
    let expectedLabel: String?
    let observedName: String
    let confidence: Confidence
    let source: String
    let downgradeNote: String
    let appMetadata: String
    let argvAvailability: String
    let cwdAvailability: String
    let executablePath: String
    let commandLine: String
    let cwd: String
}

struct FixtureExpectation {
    let scenario: String
    let projectName: String
    let displayName: String
    let groupingExpectation: String
}

let fixtureExpectations: [FixtureExpectation] = [
    .init(scenario: "Java `-jar`", projectName: "dev-monitor-java-jar", displayName: "Java Jar Fixture", groupingExpectation: "Group as Java with a jar-style launch context."),
    .init(scenario: "Java main class", projectName: "dev-monitor-java-main", displayName: "Java Main Class Fixture", groupingExpectation: "Group as Java with a direct main-class launch context."),
    .init(scenario: "Gradle daemon scenario", projectName: "dev-monitor-gradle-daemon", displayName: "Gradle Daemon Fixture", groupingExpectation: "Group as Java/Gradle, with the daemon as the primary long-lived runtime."),
    .init(scenario: "Spring Boot app", projectName: "dev-monitor-spring-boot", displayName: "Spring Boot Fixture", groupingExpectation: "Group as a Spring Boot Java app, distinct from the daemon-only scenario."),
    .init(scenario: "Node script", projectName: "dev-monitor-node-script", displayName: "Node Script Fixture", groupingExpectation: "Group as Node with a direct script launch context."),
    .init(scenario: "`npm run dev`", projectName: "dev-monitor-npm-dev", displayName: "NPM Dev Fixture", groupingExpectation: "Group as Node with an npm project root and `dev` script context."),
    .init(scenario: "`pnpm` repo scenario", projectName: "dev-monitor-pnpm-repo", displayName: "PNPM Workspace Fixture", groupingExpectation: "Group as a Node workspace/repo rooted under `pnpm`."),
    .init(scenario: "Memory hog CLI", projectName: "dev-monitor-memory-hog", displayName: "Memory Hog Fixture", groupingExpectation: "Group as a standalone CLI and show it as a high-footprint process."),
    .init(scenario: "CPU hog CLI", projectName: "dev-monitor-cpu-hog", displayName: "CPU Hog Fixture", groupingExpectation: "Group as a standalone CLI and show it as a high-CPU process.")
]

struct CLI {
    let mode: String
    let benchmarkOutput: String?
    let corpusOutput: String?
    let matrixSeconds: Int
    let warmupSeconds: Int
    let sampleCount: Int
    let sampleIntervalMillis: Int
    let benchmarkIterations: Int

    static func parse() -> CLI {
        var mode = "all"
        var benchmarkOutput: String?
        var corpusOutput: String?
        var matrixSeconds = 24
        var warmupSeconds = 4
        var sampleCount = 14
        var sampleIntervalMillis = 350
        var benchmarkIterations = 20

        var index = 1
        while index < CommandLine.arguments.count {
            let arg = CommandLine.arguments[index]
            switch arg {
            case "cpu-benchmark", "command-corpus", "all":
                mode = arg
            case "--benchmark-output":
                index += 1
                guard index < CommandLine.arguments.count else { fatalError("--benchmark-output requires a path") }
                benchmarkOutput = CommandLine.arguments[index]
            case "--corpus-output":
                index += 1
                guard index < CommandLine.arguments.count else { fatalError("--corpus-output requires a path") }
                corpusOutput = CommandLine.arguments[index]
            case "--matrix-seconds":
                index += 1
                guard index < CommandLine.arguments.count else { fatalError("--matrix-seconds requires a value") }
                matrixSeconds = Int(CommandLine.arguments[index]) ?? matrixSeconds
            case "--warmup-seconds":
                index += 1
                guard index < CommandLine.arguments.count else { fatalError("--warmup-seconds requires a value") }
                warmupSeconds = Int(CommandLine.arguments[index]) ?? warmupSeconds
            case "--sample-count":
                index += 1
                guard index < CommandLine.arguments.count else { fatalError("--sample-count requires a value") }
                sampleCount = Int(CommandLine.arguments[index]) ?? sampleCount
            case "--sample-interval-ms":
                index += 1
                guard index < CommandLine.arguments.count else { fatalError("--sample-interval-ms requires a value") }
                sampleIntervalMillis = Int(CommandLine.arguments[index]) ?? sampleIntervalMillis
            case "--benchmark-iterations":
                index += 1
                guard index < CommandLine.arguments.count else { fatalError("--benchmark-iterations requires a value") }
                benchmarkIterations = Int(CommandLine.arguments[index]) ?? benchmarkIterations
            case "--help", "-h":
                print("""
                Usage:
                  swift scripts/p1_research.swift [all|cpu-benchmark|command-corpus] [options]

                Options:
                  --benchmark-output PATH
                  --corpus-output PATH
                  --matrix-seconds N
                  --warmup-seconds N
                  --sample-count N
                  --sample-interval-ms N
                  --benchmark-iterations N
                """)
                exit(0)
            default:
                break
            }
            index += 1
        }

        return CLI(
            mode: mode,
            benchmarkOutput: benchmarkOutput,
            corpusOutput: corpusOutput,
            matrixSeconds: matrixSeconds,
            warmupSeconds: warmupSeconds,
            sampleCount: sampleCount,
            sampleIntervalMillis: sampleIntervalMillis,
            benchmarkIterations: benchmarkIterations
        )
    }
}

final class ResearchCollector {
    private let repoRoot: URL
    private let fixturesRoot: URL
    private let nullDevice = URL(fileURLWithPath: "/dev/null")

    init(repoRoot: URL) {
        self.repoRoot = repoRoot
        self.fixturesRoot = repoRoot.appendingPathComponent("MonitorFixtures")
    }

    func generateBenchmarkReport(cli: CLI) throws -> String {
        let matrix = try startFixtureMatrix(seconds: cli.matrixSeconds)
        defer {
            if matrix.isRunning {
                matrix.terminate()
            }
        }

        Thread.sleep(forTimeInterval: Double(cli.warmupSeconds))
        let frames = try collectFrames(count: cli.sampleCount, intervalMillis: cli.sampleIntervalMillis)
        let result = buildCpuBenchmarkResult(frames: frames, iterations: cli.benchmarkIterations)
        return renderBenchmark(result: result)
    }

    func generateCorpusReport(cli: CLI) throws -> String {
        let matrix = try startFixtureMatrix(seconds: cli.matrixSeconds)
        defer {
            if matrix.isRunning {
                matrix.terminate()
            }
        }

        Thread.sleep(forTimeInterval: Double(cli.warmupSeconds))
        let frames = try collectFrames(count: max(cli.sampleCount, 8), intervalMillis: cli.sampleIntervalMillis)
        let latest = frames.last?.processes ?? [:]
        let rows = buildCorpusRows(processes: latest)
        return renderCorpus(rows: rows, frames: frames)
    }

    private func startFixtureMatrix(seconds: Int) throws -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [
            fixturesRoot.appendingPathComponent("bin/start-matrix.sh").path,
            "--run-for",
            String(seconds)
        ]
        try process.run()
        return process
    }

    private func collectFrames(count: Int, intervalMillis: Int) throws -> [SampleFrame] {
        var frames: [SampleFrame] = []
        frames.reserveCapacity(count)
        for _ in 0..<count {
            let hostInfo = try readHostCPUInfo()
            let processes = readProcessTable()
            frames.append(
                SampleFrame(
                    timestamp: Date(),
                    hostTicks: hostInfo.hostTicks,
                    processorCount: hostInfo.processorCount,
                    processes: processes
                )
            )
            Thread.sleep(forTimeInterval: Double(intervalMillis) / 1000.0)
        }
        return frames
    }

    private func readHostCPUInfo() throws -> (hostTicks: Double, processorCount: Int) {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let kr: kern_return_t = withUnsafeMutableBytes(of: &info) { raw in
            guard let base = raw.baseAddress?.assumingMemoryBound(to: integer_t.self) else {
                return KERN_INVALID_ADDRESS
            }
            return host_statistics64(mach_host_self(), HOST_CPU_LOAD_INFO, base, &count)
        }
        guard kr == KERN_SUCCESS else {
            throw NSError(domain: "p1.research", code: Int(kr), userInfo: [NSLocalizedDescriptionKey: "host_statistics64 failed with \(kr)"])
        }
        let ticks = Double(info.cpu_ticks.0 + info.cpu_ticks.1 + info.cpu_ticks.2 + info.cpu_ticks.3)
        return (ticks, max(1, ProcessInfo.processInfo.activeProcessorCount))
    }

    private func readProcessTable() -> [pid_t: ProcessRecord] {
        let appMetadata = readAppMetadataByPID()
        let pids = readAllPIDs()
        var records: [pid_t: ProcessRecord] = [:]
        records.reserveCapacity(pids.count)

        for pid in pids where pid > 0 {
            guard let bsdInfo = readBSDInfo(pid: pid) else { continue }
            let exePath = readExecutablePath(pid: pid)
            let basename = exePath.map { URL(fileURLWithPath: $0).lastPathComponent }.flatMap { $0.isEmpty ? nil : $0 } ?? "unknown"
            let cwd = readCurrentWorkingDirectory(pid: pid)
            let argv = readCommandLine(pid: pid)
            let sessionID = getsid(pid)
            let taskInfo = readTaskInfo(pid: pid)
            let rusage = readRusage(pid: pid)
            let stableKey = stableKey(pid: pid, startSeconds: bsdInfo.pbi_start_tvsec, startMicros: bsdInfo.pbi_start_tvusec)
            records[pid] = ProcessRecord(
                pid: pid,
                ppid: pid_t(bsdInfo.pbi_ppid),
                uid: bsdInfo.pbi_uid,
                pgid: pid_t(bsdInfo.pbi_pgid),
                sessionID: sessionID,
                startSeconds: bsdInfo.pbi_start_tvsec,
                startMicros: bsdInfo.pbi_start_tvusec,
                basename: basename,
                executablePath: exePath,
                cwd: cwd,
                argv: argv,
                appMetadata: appMetadata[pid],
                taskInfo: taskInfo,
                rusage: rusage
            )
            _ = stableKey
        }
        return records
    }

    private func readAllPIDs() -> [pid_t] {
        var buffer = [pid_t](repeating: 0, count: 8192)
        let bytes = buffer.withUnsafeMutableBytes { raw in
            proc_listpids(UInt32(PROC_ALL_PIDS), UInt32(0), raw.baseAddress, Int32(raw.count))
        }
        guard bytes > 0 else { return [] }
        let count = Int(bytes) / MemoryLayout<pid_t>.stride
        return Array(buffer.prefix(count))
    }

    private func readBSDInfo(pid: pid_t) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let expected = MemoryLayout<proc_bsdinfo>.stride
        let bytes = withUnsafeMutableBytes(of: &info) { raw in
            proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, raw.baseAddress, Int32(raw.count))
        }
        guard bytes == expected else { return nil }
        return info
    }

    private func readTaskInfo(pid: pid_t) -> proc_taskinfo? {
        var info = proc_taskinfo()
        let expected = MemoryLayout<proc_taskinfo>.stride
        let bytes = withUnsafeMutableBytes(of: &info) { raw in
            proc_pidinfo(pid, PROC_PIDTASKINFO, 0, raw.baseAddress, Int32(raw.count))
        }
        guard bytes == expected else { return nil }
        return info
    }

    private func readRusage(pid: pid_t) -> rusage_info_current? {
        var info = rusage_info_current()
        let result: Int32 = withUnsafeMutableBytes(of: &info) { raw in
            guard let base = raw.baseAddress else { return -1 }
            let ptr = base.assumingMemoryBound(to: rusage_info_t?.self)
            return proc_pid_rusage(pid, RUSAGE_INFO_CURRENT, ptr)
        }
        guard result == 0 else { return nil }
        return info
    }

    private func readExecutablePath(pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        let result = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard result > 0 else { return nil }
        let path = String(cString: buffer)
        return path.isEmpty ? nil : path
    }

    private func readCurrentWorkingDirectory(pid: pid_t) -> String? {
        var info = proc_vnodepathinfo()
        let expected = MemoryLayout<proc_vnodepathinfo>.stride
        let bytes = withUnsafeMutableBytes(of: &info) { raw in
            proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, raw.baseAddress, Int32(raw.count))
        }
        guard bytes == expected else { return nil }

        guard let cdirOffset = MemoryLayout<proc_vnodepathinfo>.offset(of: \.pvi_cdir),
              let pathOffset = MemoryLayout<vnode_info_path>.offset(of: \.vip_path) else {
            return nil
        }

        return withUnsafeBytes(of: info) { raw in
            guard let base = raw.baseAddress else { return nil }
            let ptr = base.advanced(by: cdirOffset + pathOffset).assumingMemoryBound(to: CChar.self)
            guard ptr.pointee != 0 else { return nil }
            let path = String(cString: ptr)
            return path.isEmpty ? nil : path
        }
    }

    private func readCommandLine(pid: pid_t) -> [String]? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size: size_t = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0 else { return nil }
        guard size > 0 else { return nil }

        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0 else { return nil }
        guard size > MemoryLayout<Int32>.size else { return nil }

        var argc: Int32 = 0
        withUnsafeMutableBytes(of: &argc) { argcBytes in
            argcBytes.copyBytes(from: buffer.prefix(MemoryLayout<Int32>.size))
        }
        let argvBytes = buffer.dropFirst(MemoryLayout<Int32>.size)
        var offset = 0
        var arguments: [String] = []
        arguments.reserveCapacity(max(1, Int(argc)))

        while offset < argvBytes.count, argvBytes[argvBytes.index(argvBytes.startIndex, offsetBy: offset)] == 0 {
            offset += 1
        }

        while offset < argvBytes.count && arguments.count < max(1, Int(argc)) {
            while offset < argvBytes.count, argvBytes[argvBytes.index(argvBytes.startIndex, offsetBy: offset)] == 0 {
                offset += 1
            }
            guard offset < argvBytes.count else { break }
            let start = offset
            while offset < argvBytes.count, argvBytes[argvBytes.index(argvBytes.startIndex, offsetBy: offset)] != 0 {
                offset += 1
            }
            let slice = argvBytes[argvBytes.index(argvBytes.startIndex, offsetBy: start)..<argvBytes.index(argvBytes.startIndex, offsetBy: offset)]
            let argument = String(decoding: slice, as: UTF8.self)
            if !argument.isEmpty {
                arguments.append(argument)
            }
        }

        return arguments.isEmpty ? nil : arguments
    }

    private func readAppMetadataByPID() -> [pid_t: AppMetadata] {
        var mapping: [pid_t: AppMetadata] = [:]
        for app in NSWorkspace.shared.runningApplications where app.processIdentifier > 0 {
            guard let name = app.localizedName, !name.isEmpty else { continue }
            mapping[app.processIdentifier] = AppMetadata(
                localizedName: name,
                bundleIdentifier: app.bundleIdentifier,
                bundleURL: app.bundleURL?.path,
                executableURL: app.executableURL?.path,
                iconToken: app.bundleIdentifier ?? app.executableURL?.lastPathComponent
            )
        }
        return mapping
    }

    private func readExecutablePath(from record: ProcessRecord) -> String {
        record.executablePath ?? record.basename
    }

    private func stableKey(pid: pid_t, startSeconds: UInt64, startMicros: UInt64) -> String {
        "\(pid)-\(startSeconds)-\(startMicros)"
    }

    private func buildCpuBenchmarkResult(frames: [SampleFrame], iterations: Int) -> CpuBenchmarkResult {
        let candidates = selectBenchmarkCandidates(from: frames)
        let taskBenchmark = measureFormulaOverhead(pids: candidates, iterations: iterations, formula: .task)
        let rusageBenchmark = measureFormulaOverhead(pids: candidates, iterations: iterations, formula: .rusage)

        let samples = buildFormulaSamples(frames: frames)
        let ordering = compareFormulaOrdering(samples: samples)
        let topLinesTask = topLines(from: samples, field: \FormulaSample.taskScore)
        let topLinesRusage = topLines(from: samples, field: \FormulaSample.rusageScore)
        let cpuHogHitsTask = topFixtureHits(samples: samples, targetName: "cpu", field: \FormulaSample.taskScore)
        let cpuHogHitsRusage = topFixtureHits(samples: samples, targetName: "cpu", field: \FormulaSample.rusageScore)
        let memoryHogHitsTask = topFixtureHits(samples: samples, targetName: "memory", field: \FormulaSample.taskScore)
        let memoryHogHitsRusage = topFixtureHits(samples: samples, targetName: "memory", field: \FormulaSample.rusageScore)

        let taskNotes = [
            "Uses `PROC_PIDTASKINFO` with `pti_total_user + pti_total_system`.",
            "Time is normalized against `host_statistics64(HOST_CPU_LOAD_INFO)` so the numbers are comparable across intervals.",
            "Benchmark loop recorded \(taskBenchmark.calls) successful reads and \(taskBenchmark.misses) misses."
        ]
        let rusageNotes = [
            "Uses `proc_pid_rusage(..., RUSAGE_INFO_CURRENT, ...)` with `ri_user_ptime + ri_system_ptime`.",
            "The same host denominator was used for stability comparison, but the raw counter unit is not documented in the headers.",
            "Benchmark loop recorded \(rusageBenchmark.calls) successful reads and \(rusageBenchmark.misses) misses."
        ]

        let chosenPath: String
        if abs(taskBenchmark.microsPerCall - rusageBenchmark.microsPerCall) <= max(0.10 * min(taskBenchmark.microsPerCall, rusageBenchmark.microsPerCall), 0.05),
           ordering.topFiveOverlap >= 0.6 {
            chosenPath = "Choose `proc_pid_rusage` because it matches the ranking behavior, exposes the metrics needed for later phases, and its overhead is close enough to `PROC_PIDTASKINFO` that the richer call wins on reuse."
        } else if taskBenchmark.microsPerCall < rusageBenchmark.microsPerCall {
            chosenPath = "Choose `PROC_PIDTASKINFO` because the microbenchmark shows it is materially cheaper, and the ranking behavior is not worse enough to justify the richer call on the CPU path alone."
        } else {
            chosenPath = "Choose `proc_pid_rusage` because it remains the better fit once memory/disk/energy sampling is included and the benchmark does not show a meaningful regression."
        }

        let knownInaccuracies = [
            "The benchmark is wall-clock based, so fixture churn and scheduler noise can move the microseconds per call numbers by a few percent.",
            "The kernel headers expose the process CPU counters but do not document the exact UI normalization used by Activity Monitor.",
            "Host normalization uses `host_statistics64(HOST_CPU_LOAD_INFO)` ticks, so the result is a stable comparison metric rather than a claim of exact UI parity.",
            "Any PID that exits between the read and the score calculation is dropped from that sample, which slightly favors longer-lived fixtures."
        ]

        return CpuBenchmarkResult(
            sampleCount: samples.count,
            candidateCount: candidates.count,
            taskMicrosPerCall: taskBenchmark.microsPerCall,
            rusageMicrosPerCall: rusageBenchmark.microsPerCall,
            taskMisses: taskBenchmark.misses,
            rusageMisses: rusageBenchmark.misses,
            topOneAgreement: ordering.topOneAgreement,
            topFiveOverlap: ordering.topFiveOverlap,
            cpuHogTopHitsTask: cpuHogHitsTask,
            cpuHogTopHitsRusage: cpuHogHitsRusage,
            memoryHogTopHitsTask: memoryHogHitsTask,
            memoryHogTopHitsRusage: memoryHogHitsRusage,
            taskNotes: taskNotes,
            rusageNotes: rusageNotes,
            chosenPath: chosenPath,
            knownInaccuracies: knownInaccuracies,
            topTaskLines: topLinesTask,
            topRusageLines: topLinesRusage
        )
    }

    private enum FormulaKind {
        case task
        case rusage
    }

    private struct OverheadResult {
        let calls: Int
        let misses: Int
        let microsPerCall: Double
    }

    private func measureFormulaOverhead(pids: [pid_t], iterations: Int, formula: FormulaKind) -> OverheadResult {
        let start = DispatchTime.now().uptimeNanoseconds
        var calls = 0
        var misses = 0
        for _ in 0..<iterations {
            for pid in pids {
                switch formula {
                case .task:
                    if readTaskInfo(pid: pid) != nil {
                        calls += 1
                    } else {
                        misses += 1
                    }
                case .rusage:
                    if readRusage(pid: pid) != nil {
                        calls += 1
                    } else {
                        misses += 1
                    }
                }
            }
        }
        let elapsedMicros = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000.0
        let denom = max(1, calls)
        return OverheadResult(calls: calls, misses: misses, microsPerCall: elapsedMicros / Double(denom))
    }

    private func selectBenchmarkCandidates(from frames: [SampleFrame]) -> [pid_t] {
        let targetFrame = frames.last?.processes ?? [:]
        let currentUID = getuid()
        var candidates = Set<pid_t>()

        candidates.insert(pid_t(getpid()))

        for expectation in fixtureExpectations {
            if let match = targetFrame.values.max(by: { scoreFixture(process: $0, expectation: expectation) < scoreFixture(process: $1, expectation: expectation) }),
               scoreFixture(process: match, expectation: expectation) > 0 {
                candidates.insert(match.pid)
            }
        }

        let desktop = selectDesktopApps(from: targetFrame)
        for pid in desktop {
            candidates.insert(pid)
        }

        for record in targetFrame.values where record.uid != currentUID {
            candidates.insert(record.pid)
            if candidates.count >= 18 {
                break
            }
        }

        return Array(candidates).sorted()
    }

    private func scoreFixture(process: ProcessRecord, expectation: FixtureExpectation) -> Int {
        let haystacks = [
            process.executablePath ?? "",
            process.cwd ?? "",
            process.argv?.joined(separator: " ") ?? "",
            process.appMetadata?.localizedName ?? "",
            process.basename
        ].joined(separator: " ").lowercased()
        let needle = expectation.projectName.lowercased()
        let scenario = expectation.scenario.lowercased()
        let display = expectation.displayName.lowercased()
        var score = 0
        if haystacks.contains(needle) { score += 50 }
        if haystacks.contains(scenario.replacingOccurrences(of: "`", with: "")) { score += 20 }
        if haystacks.contains(display.replacingOccurrences(of: "`", with: "")) { score += 10 }
        if haystacks.contains("java") && display.contains("java") { score += 5 }
        if haystacks.contains("node") && display.contains("node") { score += 5 }
        return score
    }

    private func selectDesktopApps(from processes: [pid_t: ProcessRecord]) -> [pid_t] {
        let preferredNames = [
            "Finder",
            "Dock",
            "Safari",
            "Google Chrome",
            "Arc",
            "Slack",
            "Visual Studio Code",
            "Code",
            "Xcode",
            "ChatGPT",
            "Terminal"
        ]
        let running = NSWorkspace.shared.runningApplications
        var selected: [pid_t] = []
        for name in preferredNames {
            if let app = running.first(where: { $0.localizedName == name || $0.localizedName?.localizedCaseInsensitiveContains(name) == true }),
               let record = processes[app.processIdentifier] {
                selected.append(record.pid)
            }
        }
        return selected
    }

    private struct OrderingResult {
        let topOneAgreement: Double
        let topFiveOverlap: Double
    }

    private func compareFormulaOrdering(samples: [FormulaSample]) -> OrderingResult {
        guard !samples.isEmpty else { return OrderingResult(topOneAgreement: 0, topFiveOverlap: 0) }
        var totalTopOne = 0
        var totalTopFive = 0
        var comparisons = 0
        for sample in samples {
            guard let _ = sample.taskScore, let _ = sample.rusageScore else { continue }
            comparisons += 1
            let taskTop = topIDs(samples: samples, keyPath: \FormulaSample.taskScore, limit: 5)
            let rusageTop = topIDs(samples: samples, keyPath: \FormulaSample.rusageScore, limit: 5)
            if taskTop.first == rusageTop.first {
                totalTopOne += 1
            }
            let overlap = Set(taskTop).intersection(Set(rusageTop)).count
            totalTopFive += overlap
        }
        guard comparisons > 0 else { return OrderingResult(topOneAgreement: 0, topFiveOverlap: 0) }
        return OrderingResult(
            topOneAgreement: Double(totalTopOne) / Double(comparisons),
            topFiveOverlap: Double(totalTopFive) / Double(comparisons * 5)
        )
    }

    private func buildFormulaSamples(frames: [SampleFrame]) -> [FormulaSample] {
        guard frames.count >= 2 else { return [] }
        var samples: [FormulaSample] = []
        for index in 1..<frames.count {
            let previous = frames[index - 1]
            let current = frames[index]
            let hostDelta = max(1.0, current.hostTicks - previous.hostTicks)
            let pidSet = Set(previous.processes.keys).intersection(current.processes.keys)
            for pid in pidSet {
                guard let prev = previous.processes[pid], let now = current.processes[pid] else { continue }
                let taskPrev = processCPUTime(from: prev.taskInfo)
                let taskNow = processCPUTime(from: now.taskInfo)
                let rusagePrev = processCPUTime(from: prev.rusage)
                let rusageNow = processCPUTime(from: now.rusage)
                let taskDelta = delta(now: taskNow, previous: taskPrev)
                let rusageDelta = delta(now: rusageNow, previous: rusagePrev)
                let taskScore = taskDelta.map { $0 / hostDelta * 100.0 * Double(current.processorCount) }
                let rusageScore = rusageDelta.map { $0 / hostDelta * 100.0 * Double(current.processorCount) }
                samples.append(
                    FormulaSample(
                        pid: pid,
                        stableKey: stableKey(pid: pid, startSeconds: now.startSeconds, startMicros: now.startMicros),
                        taskTicks: taskDelta,
                        rusageTicks: rusageDelta,
                        taskScore: taskScore,
                        rusageScore: rusageScore
                    )
                )
            }
        }
        return samples
    }

    private func processCPUTime(from info: proc_taskinfo?) -> Double? {
        guard let info else { return nil }
        return Double(info.pti_total_user + info.pti_total_system)
    }

    private func processCPUTime(from info: rusage_info_current?) -> Double? {
        guard let info else { return nil }
        return Double(info.ri_user_ptime + info.ri_system_ptime)
    }

    private func delta(now: Double?, previous: Double?) -> Double? {
        guard let now, let previous else { return nil }
        let value = now - previous
        return max(0, value)
    }

    private func topIDs(samples: [FormulaSample], keyPath: KeyPath<FormulaSample, Double?>, limit: Int) -> [pid_t] {
        samples
            .compactMap { sample -> (pid_t, Double)? in
                guard let value = sample[keyPath: keyPath] else { return nil }
                return (sample.pid, value)
            }
            .sorted { $0.1 > $1.1 }
            .prefix(limit)
            .map { $0.0 }
    }

    private func topLines(from samples: [FormulaSample], field: KeyPath<FormulaSample, Double?>) -> [String] {
        let top = samples
            .compactMap { sample -> (pid_t, Double, String)? in
                guard let value = sample[keyPath: field] else { return nil }
                return (sample.pid, value, sample.stableKey)
            }
            .sorted { $0.1 > $1.1 }
            .prefix(8)
        return top.map { "PID \($0.0): \(_format($0.1)) (\($0.2))" }
    }

    private func topFixtureHits(samples: [FormulaSample], targetName: String, field: KeyPath<FormulaSample, Double?>) -> Int {
        let top = samples
            .compactMap { sample -> (pid_t, Double, String)? in
                guard let value = sample[keyPath: field] else { return nil }
                return (sample.pid, value, sample.stableKey)
            }
            .sorted { $0.1 > $1.1 }
            .prefix(5)
        let target = targetName.lowercased()
        return top.filter { $0.2.lowercased().contains(target) }.count
    }

    private func buildCorpusRows(processes: [pid_t: ProcessRecord]) -> [CorpusRow] {
        var rows: [CorpusRow] = []
        let currentUID = getuid()
        let selfPID = getpid()

        if let selfRecord = processes[selfPID] {
            rows.append(makeCorpusRow(category: "self", process: selfRecord, expected: "Research generator", processes: processes))
        }

        for expectation in fixtureExpectations {
            if let record = bestFixtureMatch(expectation: expectation, processes: processes) {
                rows.append(makeCorpusRow(category: "fixture", process: record, expected: expectation.displayName, processes: processes))
            } else {
                rows.append(
                    CorpusRow(
                        category: "fixture",
                        pid: -1,
                        stableKey: "unavailable",
                        expectedLabel: expectation.displayName,
                        observedName: "unavailable",
                        confidence: .unknown,
                        source: expectation.projectName,
                        downgradeNote: "No live process matched this fixture during the sampling window.",
                        appMetadata: "missing",
                        argvAvailability: "missing",
                        cwdAvailability: "missing",
                        executablePath: "missing",
                        commandLine: "missing",
                        cwd: "missing"
                    )
                )
            }
        }

        for record in selectDesktopAppRecords(processes: processes) {
            rows.append(makeCorpusRow(category: "desktop-app", process: record, expected: nil, processes: processes))
        }

        let rootCandidates = processes.values
            .filter { $0.uid != currentUID }
            .sorted { $0.pid < $1.pid }
            .prefix(3)
        for record in rootCandidates {
            rows.append(makeCorpusRow(category: "other-user", process: record, expected: nil, processes: processes))
        }

        return rows
    }

    private func bestFixtureMatch(expectation: FixtureExpectation, processes: [pid_t: ProcessRecord]) -> ProcessRecord? {
        processes.values.max { lhs, rhs in
            scoreFixtureMatch(process: lhs, expectation: expectation) < scoreFixtureMatch(process: rhs, expectation: expectation)
        }.flatMap { best in
            scoreFixtureMatch(process: best, expectation: expectation) > 0 ? best : nil
        }
    }

    private func scoreFixtureMatch(process: ProcessRecord, expectation: FixtureExpectation) -> Int {
        let name = [
            process.appMetadata?.localizedName ?? "",
            process.basename,
            process.executablePath ?? "",
            process.cwd ?? "",
            process.argv?.joined(separator: " ") ?? ""
        ].joined(separator: " ").lowercased()
        let tokens = fixtureMatchTokens(for: expectation)
        return tokens.contains(where: { name.contains($0) }) ? 100 : 0
    }

    private func fixtureMatchTokens(for expectation: FixtureExpectation) -> [String] {
        let project = expectation.projectName.lowercased()
        let shortProject = project.replacingOccurrences(of: "dev-monitor-", with: "")
        let display = expectation.displayName.lowercased().replacingOccurrences(of: " fixture", with: "")
        let scenario = expectation.scenario.lowercased().replacingOccurrences(of: "`", with: "")

        var tokens: [String] = [project, shortProject, display, scenario]

        switch shortProject {
        case "java-jar":
            tokens.append("java -jar")
        case "java-main":
            tokens.append("java main")
        case "gradle-daemon":
            tokens.append("gradle daemon")
        case "spring-boot":
            tokens.append("spring boot")
        case "node-script":
            tokens.append("node script")
        case "npm-dev":
            tokens.append("npm run dev")
        case "pnpm-repo":
            tokens.append("pnpm")
        case "memory-hog":
            tokens.append("memory hog")
        case "cpu-hog":
            tokens.append("cpu hog")
        default:
            break
        }

        return tokens.filter { !$0.isEmpty }
    }

    private func selectDesktopAppRecords(processes: [pid_t: ProcessRecord]) -> [ProcessRecord] {
        let preferred = [
            "Finder",
            "Dock",
            "Safari",
            "Google Chrome",
            "Arc",
            "Slack",
            "Visual Studio Code",
            "Code",
            "Xcode",
            "ChatGPT",
            "Terminal"
        ]
        let running = NSWorkspace.shared.runningApplications
        var records: [ProcessRecord] = []
        for name in preferred {
            if let app = running.first(where: { $0.localizedName == name || $0.localizedName?.localizedCaseInsensitiveContains(name) == true }),
               let record = processes[app.processIdentifier] {
                records.append(record)
            }
        }
        return records
    }

    private func makeCorpusRow(category: String, process: ProcessRecord, expected: String?, processes: [pid_t: ProcessRecord]) -> CorpusRow {
        let nameResult = inferDisplayName(for: process)
        let cmd = process.argv?.map(shellQuote).joined(separator: " ") ?? "missing"
        let cwd = process.cwd ?? "missing"
        let app = process.appMetadata.map {
            [$0.localizedName, $0.bundleIdentifier ?? "nil", $0.bundleURL ?? "nil", $0.executableURL ?? "nil"]
                .joined(separator: " | ")
        } ?? "missing"
        let argvAvailability = process.argv == nil ? "missing" : "present (\(process.argv?.count ?? 0) args)"
        let cwdAvailability = process.cwd == nil ? "missing" : "present"
        let executablePath = process.executablePath ?? "missing"
        let stableKey = stableKey(pid: process.pid, startSeconds: process.startSeconds, startMicros: process.startMicros)
        return CorpusRow(
            category: category,
            pid: process.pid,
            stableKey: stableKey,
            expectedLabel: expected,
            observedName: nameResult.name,
            confidence: nameResult.confidence,
            source: nameResult.source,
            downgradeNote: nameResult.downgradeNote,
            appMetadata: app,
            argvAvailability: argvAvailability,
            cwdAvailability: cwdAvailability,
            executablePath: executablePath,
            commandLine: cmd,
            cwd: cwd
        )
    }

    private struct NameInference {
        let name: String
        let confidence: Confidence
        let source: String
        let downgradeNote: String
    }

    private func inferDisplayName(for process: ProcessRecord) -> NameInference {
        var downgrades: [String] = []
        if let metadata = process.appMetadata, !metadata.localizedName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return NameInference(
                name: metadata.localizedName,
                confidence: .exact,
                source: "NSRunningApplication.localizedName",
                downgradeNote: "No fallback needed."
            )
        } else {
            downgrades.append("app metadata unavailable")
        }

        if let argv = process.argv, !argv.isEmpty {
            let lowerJoined = argv.map { $0.lowercased() }
            if let jarIndex = argv.firstIndex(of: "-jar") {
                if jarIndex + 1 < argv.count {
                    let jar = URL(fileURLWithPath: argv[jarIndex + 1]).deletingPathExtension().lastPathComponent
                    if !jar.isEmpty {
                        return NameInference(
                            name: jar,
                            confidence: .inferred,
                            source: "argv -jar",
                            downgradeNote: downgrades.joined(separator: "; ") + "; used jar basename."
                        )
                    }
                }
                if let cwd = process.cwd {
                    return NameInference(
                        name: URL(fileURLWithPath: cwd).lastPathComponent,
                        confidence: .weak,
                        source: "cwd fallback for Java jar",
                        downgradeNote: downgrades.joined(separator: "; ") + "; jar path was truncated or missing."
                    )
                }
            }

            if lowerJoined.first?.contains("java") == true {
                if let mainClass = argv.first(where: { $0.contains(".") && !$0.contains("/") && !$0.hasPrefix("-") && !$0.hasSuffix(".jar") }) {
                    let last = mainClass.split(separator: ".").last.map(String.init) ?? mainClass
                    return NameInference(
                        name: last,
                        confidence: .inferred,
                        source: "argv main-class hint",
                        downgradeNote: downgrades.joined(separator: "; ") + "; used class segment."
                    )
                }
                if let cwd = process.cwd {
                    return NameInference(
                        name: URL(fileURLWithPath: cwd).lastPathComponent,
                        confidence: .weak,
                        source: "cwd fallback for Java",
                        downgradeNote: downgrades.joined(separator: "; ") + "; generic Java command line."
                    )
                }
            }

            if let scriptIndex = argv.firstIndex(where: { arg in
                let lower = arg.lowercased()
                return lower.hasSuffix(".js") || lower.hasSuffix(".mjs") || lower.hasSuffix(".cjs") || lower.hasSuffix(".ts") || lower.contains("/")
            }) {
                let script = URL(fileURLWithPath: argv[scriptIndex]).deletingPathExtension().lastPathComponent
                if !script.isEmpty {
                    return NameInference(
                        name: script,
                        confidence: .inferred,
                        source: "argv script path",
                        downgradeNote: downgrades.joined(separator: "; ") + "; used first meaningful script path."
                    )
                }
            }

            if let first = argv.first?.lowercased(), ["npm", "pnpm", "yarn", "node"].contains(first) {
                if let cwd = process.cwd {
                    let folder = URL(fileURLWithPath: cwd).lastPathComponent
                    if !folder.isEmpty {
                        return NameInference(
                            name: folder,
                            confidence: .inferred,
                            source: "cwd fallback for runtime wrapper",
                            downgradeNote: downgrades.joined(separator: "; ") + "; runtime wrapper did not expose a specific script path."
                        )
                    }
                }
            }

            if let cwd = process.cwd {
                let folder = URL(fileURLWithPath: cwd).lastPathComponent
                if !folder.isEmpty {
                    return NameInference(
                        name: folder,
                        confidence: .weak,
                        source: "cwd repository/folder",
                        downgradeNote: downgrades.joined(separator: "; ") + "; command line was not specific enough."
                    )
                }
            }
            } else {
            downgrades.append("argv unavailable")
        }

        let genericBasenames = ["java", "node", "npm", "pnpm", "yarn", "bash", "sh", "zsh", "ruby"]
        if let cwd = process.cwd, genericBasenames.contains(process.basename.lowercased()) {
            let folder = URL(fileURLWithPath: cwd).lastPathComponent
            if !folder.isEmpty {
                return NameInference(
                    name: folder,
                    confidence: .weak,
                    source: "cwd fallback for generic runtime",
                    downgradeNote: downgrades.joined(separator: "; ") + "; executable basename was generic."
                )
            }
        }

        if !process.basename.isEmpty, process.basename.lowercased() != "unknown" {
            return NameInference(
                name: process.basename,
                confidence: .weak,
                source: "executable basename",
                downgradeNote: downgrades.joined(separator: "; ") + "; fell back to executable basename."
            )
        }

        return NameInference(
            name: "unknown",
            confidence: .unknown,
            source: "no usable source",
            downgradeNote: downgrades.isEmpty ? "No usable source found." : downgrades.joined(separator: "; ")
        )
    }

    private func shellQuote(_ value: String) -> String {
        if value.isEmpty {
            return "''"
        }
        let needsQuotes = value.contains { $0.isWhitespace || $0 == "'" || $0 == "\"" || $0 == "\\" }
        guard needsQuotes else { return value }
        let escaped = value.replacingOccurrences(of: "'", with: "'\\''")
        return "'\(escaped)'"
    }

    private func renderBenchmark(result: CpuBenchmarkResult) -> String {
        var lines: [String] = []
        lines.append("# P1.T4 CPU Benchmark")
        lines.append("")
        lines.append("Date: \(isoDate(Date()))")
        lines.append("Task: P1.T4 CPU spike")
        lines.append("")
        lines.append("## Summary")
        lines.append("")
        lines.append("The benchmark compared the two public-API CPU formulas from the plan while the fixture matrix was running.")
        lines.append("")
        lines.append("Chosen path: \(result.chosenPath)")
        lines.append("")
        lines.append("## Method")
        lines.append("")
        lines.append("- Sampled \(result.sampleCount) frames from the live process table.")
        lines.append("- Used \(result.candidateCount) candidate PIDs for the overhead microbenchmark.")
        lines.append("- Normalized process CPU deltas against `host_statistics64(HOST_CPU_LOAD_INFO)` ticks and the active processor count.")
        lines.append("- Compared top-process ordering stability across consecutive samples.")
        lines.append("")
        lines.append("## Formula Comparison")
        lines.append("")
        lines.append(markdownTable(headers: ["Formula", "Micros / call", "Misses", "Top-1 agreement", "Top-5 overlap", "Fixture hits"], rows: [
            ["`PROC_PIDTASKINFO.pti_total_user + pti_total_system`", _format(result.taskMicrosPerCall), "\(result.taskMisses)", _format(result.topOneAgreement), _format(result.topFiveOverlap), "CPU hog top hits: \(result.cpuHogTopHitsTask); memory hog top hits: \(result.memoryHogTopHitsTask)"],
            ["`proc_pid_rusage(...).ri_user_ptime + ri_system_ptime`", _format(result.rusageMicrosPerCall), "\(result.rusageMisses)", _format(result.topOneAgreement), _format(result.topFiveOverlap), "CPU hog top hits: \(result.cpuHogTopHitsRusage); memory hog top hits: \(result.memoryHogTopHitsRusage)"]
        ]))
        lines.append("")
        lines.append("## Top Process Snapshots")
        lines.append("")
        lines.append("### `PROC_PIDTASKINFO`")
        lines.append("")
        lines.append(contentsOf: bulletList(result.topTaskLines))
        lines.append("")
        lines.append("### `proc_pid_rusage`")
        lines.append("")
        lines.append(contentsOf: bulletList(result.topRusageLines))
        lines.append("")
        lines.append("## Decision")
        lines.append("")
        lines.append("- \(result.chosenPath)")
        lines.append("")
        lines.append("## Known Inaccuracies")
        lines.append("")
        lines.append(contentsOf: bulletList(result.knownInaccuracies))
        lines.append("")
        lines.append("## Formula Notes")
        lines.append("")
        lines.append("### `PROC_PIDTASKINFO`")
        lines.append("")
        lines.append(contentsOf: bulletList(result.taskNotes))
        lines.append("")
        lines.append("### `proc_pid_rusage`")
        lines.append("")
        lines.append(contentsOf: bulletList(result.rusageNotes))
        lines.append("")
        lines.append("## Validation Notes")
        lines.append("")
        lines.append("- The benchmark only uses public APIs (`proc_pidinfo`, `proc_pid_rusage`, and `host_statistics64`).")
        lines.append("- Any PID that exits mid-sample is omitted instead of being coerced into a zero value.")
        lines.append("- The host denominator is a comparison baseline, not a claim of exact Activity Monitor parity.")
        return lines.joined(separator: "\n")
    }

    private func renderCorpus(rows: [CorpusRow], frames: [SampleFrame]) -> String {
        var lines: [String] = []
        lines.append("# P1.T5 Command Context Corpus")
        lines.append("")
        lines.append("Date: \(isoDate(Date()))")
        lines.append("Task: P1.T5 command-line and CWD acquisition spike")
        lines.append("")
        lines.append("## Summary")
        lines.append("")
        lines.append("This corpus captures `argv`, raw command-line parsing, current working directory acquisition, and naming fallbacks across the fixture matrix plus any visible desktop apps.")
        lines.append("")
        lines.append("## Sampling Window")
        lines.append("")
        lines.append("- Frames captured: \(frames.count)")
        lines.append("- Self process included: yes")
        lines.append("- Same-user and other-user processes: sampled when present in the live table")
        lines.append("- Desktop apps: sampled when `NSWorkspace.runningApplications` exposed a matching live PID")
        lines.append("")
        lines.append("## Acquisition Matrix")
        lines.append("")
        lines.append(markdownTable(headers: ["Category", "PID", "Stable key", "Expected / source", "Observed name", "Confidence", "argv", "cwd", "Fallback note"], rows: rows.map { row in
            [
                row.category,
                row.pid >= 0 ? "\(row.pid)" : "n/a",
                row.stableKey,
                row.expectedLabel ?? row.source,
                row.observedName,
                row.confidence.rawValue,
                row.argvAvailability,
                row.cwdAvailability,
                row.downgradeNote
            ]
        }))
        lines.append("")
        lines.append("## Representative Rows")
        lines.append("")
        for row in rows.prefix(18) {
            lines.append("### \(row.category.capitalized) / \(row.observedName)")
            lines.append("")
            lines.append("- PID: \(row.pid >= 0 ? String(row.pid) : "n/a")")
            lines.append("- Stable key: \(row.stableKey)")
            lines.append("- Expected label: \(row.expectedLabel ?? "n/a")")
            lines.append("- App metadata: \(row.appMetadata)")
            lines.append("- Executable path: \(row.executablePath)")
            lines.append("- Command line: \(row.commandLine)")
            lines.append("- CWD: \(row.cwd)")
            lines.append("- Confidence: \(row.confidence.rawValue)")
            lines.append("- Source: \(row.source)")
            lines.append("- Fallback note: \(row.downgradeNote)")
            lines.append("")
        }
        lines.append("## Known Gaps")
        lines.append("")
        lines.append(contentsOf: bulletList([
            "Other-user command lines and cwd values are often restricted or absent, so the corpus records missing data instead of fabricating a fallback.",
            "Raw command-line parsing from `KERN_PROCARGS2` can miss exact shell quoting, so the note stores a best-effort reconstruction rather than a byte-for-byte shell transcript.",
            "Desktop app coverage depends on what is actually running at sampling time, so the corpus only lists visible apps that have a live PID."
        ]))
        return lines.joined(separator: "\n")
    }

    private func markdownTable(headers: [String], rows: [[String]]) -> String {
        let escapedRows = rows.map { $0.map { sanitizeCell($0) } }
        let headerLine = "| " + headers.map { sanitizeCell($0) }.joined(separator: " | ") + " |"
        let separator = "| " + headers.map { _ in "---" }.joined(separator: " | ") + " |"
        let body = escapedRows.map { "| " + $0.joined(separator: " | ") + " |" }
        return ([headerLine, separator] + body).joined(separator: "\n")
    }

    private func sanitizeCell(_ value: String) -> String {
        value.replacingOccurrences(of: "\n", with: "<br>").replacingOccurrences(of: "|", with: "\\|")
    }

    private func bulletList(_ values: [String]) -> [String] {
        values.map { "- \($0)" }
    }

    private func isoDate(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        return formatter.string(from: date)
    }

    private func _format(_ value: Double) -> String {
        String(format: "%.2f", value)
    }
}

let cli = CLI.parse()
let repoRoot = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let collector = ResearchCollector(repoRoot: repoRoot)

switch cli.mode {
case "cpu-benchmark":
    guard let output = cli.benchmarkOutput else {
        fputs("--benchmark-output is required for cpu-benchmark\n", stderr)
        exit(1)
    }
    try collector.generateBenchmarkReport(cli: cli).write(toFile: output, atomically: true, encoding: .utf8)
case "command-corpus":
    guard let output = cli.corpusOutput else {
        fputs("--corpus-output is required for command-corpus\n", stderr)
        exit(1)
    }
    try collector.generateCorpusReport(cli: cli).write(toFile: output, atomically: true, encoding: .utf8)
case "all":
    guard let benchmarkOutput = cli.benchmarkOutput, let corpusOutput = cli.corpusOutput else {
        fputs("Both --benchmark-output and --corpus-output are required for all\n", stderr)
        exit(1)
    }
    let benchmark = try collector.generateBenchmarkReport(cli: cli)
    try benchmark.write(toFile: benchmarkOutput, atomically: true, encoding: .utf8)
    let corpus = try collector.generateCorpusReport(cli: cli)
    try corpus.write(toFile: corpusOutput, atomically: true, encoding: .utf8)
default:
    fatalError("Unhandled mode \(cli.mode)")
}
