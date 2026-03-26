import Foundation
import XCTest
@testable import MonitorCore

final class RuntimeAnalysisNodeNamingTests: XCTestCase {

    private func analyzeNode(
        commandLine: String,
        executablePath: String = "/opt/homebrew/Cellar/node/25.8.2/bin/node",
        basename: String = "node"
    ) -> RuntimeProcessAnalysis {
        let identity = ProcessIdentity(
            pid: 9999,
            startTime: Date(timeIntervalSince1970: 1_700_000_000),
            uid: 501,
            ppid: 1,
            pgid: 9999,
            sessionId: 9999,
            executablePath: executablePath,
            basename: basename
        )
        let process = ProcessSnapshot(
            identity: identity,
            presentation: ProcessPresentation(displayName: basename)
        )
        let launchContext = ProcessLaunchContext(
            commandLine: .available(commandLine),
            currentWorkingDirectory: .available("/tmp")
        )
        return RuntimeProcessAnalyzer().analyze(
            process: process,
            launchContext: launchContext
        )
    }

    // MARK: - npx bin stub detection

    func testNpxBinStub_chromeDevtoolsMCP() {
        let result = analyzeNode(
            commandLine: "node /Users/eli/.npm/_npx/15c61037b1978c83/node_modules/.bin/chrome-devtools-mcp"
        )
        XCTAssertEqual(result.displayName, "Chrome Devtools MCP")
        XCTAssertEqual(result.runtimeKind, .node)
        XCTAssertEqual(result.namingConfidence, .high)
    }

    func testNpxBinStub_playwrightMCP() {
        let result = analyzeNode(
            commandLine: "node /Users/eli/.npm/_npx/9833c18b2d85bc59/node_modules/.bin/playwright-mcp"
        )
        XCTAssertEqual(result.displayName, "Playwright MCP")
    }

    func testNpxBinStub_context7MCP() {
        let result = analyzeNode(
            commandLine: "node /Users/eli/.npm/_npx/eea2bd7412d4593b/node_modules/.bin/context7-mcp"
        )
        XCTAssertEqual(result.displayName, "Context7 MCP")
    }

    // MARK: - npx watchdog (nested package path)

    func testNpxWatchdog_resolvesToPackageName() {
        let result = analyzeNode(
            commandLine: "/opt/homebrew/Cellar/node/25.8.2/bin/node /Users/eli/.npm/_npx/15c61037b1978c83/node_modules/chrome-devtools-mcp/build/src/telemetry/watchdog/main.js --parent-pid=2451 --app-version=0.20.3 --os-type=2"
        )
        XCTAssertEqual(result.displayName, "Chrome Devtools MCP")
        XCTAssertEqual(result.runtimeKind, .node)
    }

    // MARK: - Claude Desktop Extension MCP servers

    func testClaudeExtension_simpleId() {
        let result = analyzeNode(
            commandLine: "node /Users/eli/Library/Application Support/Claude/Claude Extensions/context7/dist/index.js"
        )
        XCTAssertEqual(result.displayName, "Context7 MCP")
        XCTAssertEqual(result.runtimeKind, .node)
        XCTAssertEqual(result.namingConfidence, .high)
        XCTAssertTrue(result.groupHints.contains("mcp"))
    }

    func testClaudeExtension_antDirNotes() {
        let result = analyzeNode(
            commandLine: "node /Users/eli/Library/Application Support/Claude/Claude Extensions/ant.dir.ant.anthropic.notes/server/index.js"
        )
        XCTAssertEqual(result.displayName, "Notes MCP")
    }

    func testClaudeExtension_antDirChromeControl() {
        let result = analyzeNode(
            commandLine: "node /Users/eli/Library/Application Support/Claude/Claude Extensions/ant.dir.ant.anthropic.chrome-control/server/index.js"
        )
        XCTAssertEqual(result.displayName, "Chrome Control MCP")
    }

    func testClaudeExtension_antDirThirdParty() {
        let result = analyzeNode(
            commandLine: "node /Users/eli/Library/Application Support/Claude/Claude Extensions/ant.dir.gh.silverstein.pdf-filler-simple/server/index.js"
        )
        XCTAssertEqual(result.displayName, "PDF Filler Simple MCP")
    }

    func testClaudeExtension_antDirIMessage() {
        let result = analyzeNode(
            commandLine: "node /Users/eli/Library/Application Support/Claude/Claude Extensions/ant.dir.ant.anthropic.imessage/server/index.js"
        )
        XCTAssertEqual(result.displayName, "Imessage MCP")
    }

    // MARK: - Project node_modules/.bin stubs

    func testProjectBinStub_nuxtDev() {
        let result = analyzeNode(
            commandLine: "node /Users/eli/projects/encima/jentro-storefront/node_modules/.bin/nuxt dev --dotenv .env.development --host 0.0.0.0 --port 3000"
        )
        XCTAssertEqual(result.displayName, "Nuxt Dev")
        XCTAssertEqual(result.runtimeKind, .node)
        XCTAssertEqual(result.namingConfidence, .high)
    }

    func testProjectBinStub_nuxtBuild() {
        let result = analyzeNode(
            commandLine: "node /Users/eli/projects/myapp/node_modules/.bin/nuxt build"
        )
        XCTAssertEqual(result.displayName, "Nuxt Build")
    }

    func testProjectBinStub_noSubcommand() {
        let result = analyzeNode(
            commandLine: "node /Users/eli/projects/foo/node_modules/.bin/some-tool --flag"
        )
        XCTAssertEqual(result.displayName, "Some Tool")
    }

    // MARK: - Regression: existing wrapper detection still works

    func testExistingWrapper_npmRunDev() {
        let result = analyzeNode(
            commandLine: "node /usr/local/lib/node_modules/npm/bin/npm-cli.js run dev"
        )
        XCTAssertEqual(result.displayName, "NPM Dev")
        XCTAssertEqual(result.runtimeKind, .node)
    }

    func testExistingWrapper_vite() {
        let result = analyzeNode(
            commandLine: "node /usr/local/bin/vite"
        )
        XCTAssertEqual(result.displayName, "Vite")
        XCTAssertEqual(result.runtimeKind, .node)
    }

    // MARK: - Regression: direct script path still works

    func testDirectScript_serverJs() {
        let result = analyzeNode(
            commandLine: "node /Users/eli/projects/myapp/server.js"
        )
        XCTAssertEqual(result.displayName, "Server")
        XCTAssertEqual(result.runtimeKind, .node)
    }

    // MARK: - MCP group hint

    func testNpxMCPServer_hasMCPGroupHint() {
        let result = analyzeNode(
            commandLine: "node /Users/eli/.npm/_npx/abc123/node_modules/.bin/playwright-mcp"
        )
        XCTAssertTrue(result.groupHints.contains("mcp"))
        XCTAssertTrue(result.groupHints.contains("bin-stub"))
    }

    func testProjectBinStub_noMCPHint() {
        let result = analyzeNode(
            commandLine: "node /Users/eli/projects/foo/node_modules/.bin/nuxt dev"
        )
        XCTAssertFalse(result.groupHints.contains("mcp"))
        XCTAssertTrue(result.groupHints.contains("bin-stub"))
    }
}
