import XCTest
@testable import MonitorBridge
@testable import MonitorCore
@testable import MonitorFixtures

final class MonitorSkeletonTests: XCTestCase {
    func testPlaceholderSnapshotHasExpectedProcessCount() {
        let snapshot = MockSnapshotCatalog.placeholderSnapshot
        XCTAssertEqual(snapshot.processesByStableKey.count, 3)
        XCTAssertEqual(snapshot.groups.count, 1)
        XCTAssertEqual(snapshot.groups.first?.groupKind, .application)
    }

    func testStubSamplerReturnsNoProcesses() throws {
        let sampler = StubProcessSampler()
        let processes = try sampler.sampleProcesses()
        XCTAssertTrue(processes.isEmpty)
    }

    func testCoreModelsRemainHashable() {
        let identity = ProcessIdentity(
            pid: 42,
            startTime: Date(timeIntervalSince1970: 1),
            uid: 501,
            ppid: 1,
            pgid: 42,
            sessionId: 501,
            executablePath: "/usr/bin/swift",
            basename: "swift"
        )
        let other = ProcessIdentity(
            pid: 42,
            startTime: Date(timeIntervalSince1970: 1),
            uid: 501,
            ppid: 1,
            pgid: 42,
            sessionId: 501,
            executablePath: "/usr/bin/swift",
            basename: "swift"
        )

        XCTAssertEqual(identity, other)
    }
}
