import XCTest
@testable import MonitorBridge
@testable import MonitorCore

final class MonitorBridgeCollectionTests: XCTestCase {
    func testStableKeyUsesPidAndStartTime() {
        let identityA = BridgeProcessIdentity(
            pid: 4242,
            ppid: 1,
            uid: 501,
            pgid: 4242,
            sessionId: 4242,
            startTVSec: 123,
            startTVUsec: 456,
            executablePath: "/usr/bin/swift",
            basename: "swift"
        )
        let identityB = BridgeProcessIdentity(
            pid: 4242,
            ppid: 1,
            uid: 501,
            pgid: 4242,
            sessionId: 4242,
            startTVSec: 123,
            startTVUsec: 457,
            executablePath: "/usr/bin/swift",
            basename: "swift"
        )

        XCTAssertEqual(identityA.pid, identityB.pid)
        XCTAssertNotEqual(identityA.stableKey, identityB.stableKey)
        XCTAssertEqual(identityA.stableKey, "4242-123-456")
    }

    func testMetricsMappingPreservesNilSemantics() {
        var raw = MBProcessMetricsRecord()
        raw.has_cpu_user_nanoseconds = false
        raw.cpu_user_nanoseconds = 999
        raw.has_cpu_system_nanoseconds = false
        raw.cpu_system_nanoseconds = 888
        raw.has_footprint_bytes = false
        raw.footprint_bytes = 777
        raw.has_resident_bytes = false
        raw.resident_bytes = 666
        raw.has_virtual_bytes = false
        raw.virtual_bytes = 555
        raw.has_disk_read_bytes = false
        raw.disk_read_bytes = 444
        raw.has_disk_write_bytes = false
        raw.disk_write_bytes = 333
        raw.has_energy_nj = false
        raw.energy_nj = 222
        raw.has_thread_count = false
        raw.thread_count = 111

        let bridgeMetrics = BridgeProcessMetrics(cMetrics: raw)
        let coreMetrics = ProcessMetrics(bridgeMetrics: bridgeMetrics)

        XCTAssertNil(bridgeMetrics.cpuUserNanoseconds)
        XCTAssertNil(bridgeMetrics.cpuSystemNanoseconds)
        XCTAssertNil(bridgeMetrics.footprintBytes)
        XCTAssertNil(bridgeMetrics.residentBytes)
        XCTAssertNil(bridgeMetrics.virtualBytes)
        XCTAssertNil(bridgeMetrics.diskReadBytes)
        XCTAssertNil(bridgeMetrics.diskWriteBytes)
        XCTAssertNil(bridgeMetrics.energyNanojoules)
        XCTAssertNil(bridgeMetrics.threadCount)

        XCTAssertNil(coreMetrics.cpuUserTime)
        XCTAssertNil(coreMetrics.cpuSystemTime)
        XCTAssertNil(coreMetrics.footprintBytes)
        XCTAssertNil(coreMetrics.residentBytes)
        XCTAssertNil(coreMetrics.virtualBytes)
        XCTAssertNil(coreMetrics.diskReadBytes)
        XCTAssertNil(coreMetrics.diskWriteBytes)
        XCTAssertNil(coreMetrics.energyNanojoules)
        XCTAssertNil(coreMetrics.threadCount)
    }

    func testSamplerIncludesCurrentProcessAndHostCounters() throws {
        let sampler = BridgeProcessSampler()
        let inventory = try sampler.sampleInventory()

        XCTAssertGreaterThan(inventory.requestedPIDCount, 0)
        XCTAssertFalse(inventory.rows.isEmpty)
        XCTAssertTrue(
            inventory.rows.contains { $0.identity.pid == ProcessInfo.processInfo.processIdentifier },
            "The raw sampler should include the test host process."
        )

        let counters = try sampler.sampleHostCPUCounters()
        XCTAssertGreaterThan(counters.totalTicks, 0)
        XCTAssertGreaterThanOrEqual(counters.userTicks + counters.systemTicks + counters.idleTicks + counters.niceTicks, counters.totalTicks)
    }

    func testLaunchContextProviderCachesByStableKey() {
        final class CounterBox: @unchecked Sendable {
            var commandLineFetchCount = 0
            var workingDirectoryFetchCount = 0
        }

        let identity = ProcessIdentity(
            pid: 4242,
            startTime: Date(timeIntervalSince1970: 8_000),
            uid: 501,
            ppid: 1,
            pgid: 4242,
            sessionId: 4242,
            executablePath: "/usr/bin/swift",
            basename: "swift"
        )

        let counterBox = CounterBox()

        let provider = LiveProcessLaunchContextProvider(
            commandLineFetcher: { _ in
                counterBox.commandLineFetchCount += 1
                return .success("swift run dev-monitor")
            },
            workingDirectoryFetcher: { _ in
                counterBox.workingDirectoryFetchCount += 1
                return .failure(.permissionDenied)
            }
        )

        let first = provider.launchContext(for: identity)
        let second = provider.launchContext(for: identity)

        if case let .available(commandLine) = first.commandLine {
            XCTAssertEqual(commandLine, "swift run dev-monitor")
        } else {
            XCTFail("Expected cached command line to be available.")
        }

        if case let .unavailable(reason) = second.currentWorkingDirectory {
            XCTAssertEqual(reason, .permissionDenied)
        } else {
            XCTFail("Expected current working directory to remain unavailable.")
        }

        XCTAssertEqual(counterBox.commandLineFetchCount, 1)
        XCTAssertEqual(counterBox.workingDirectoryFetchCount, 1)
    }
}
