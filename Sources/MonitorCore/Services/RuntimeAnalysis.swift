import Foundation

public struct RuntimeClassification: Codable, Hashable, Sendable {
    public var kind: RuntimeKind
    public var confidence: NamingConfidence
    public var groupHints: [String]

    public init(
        kind: RuntimeKind,
        confidence: NamingConfidence,
        groupHints: [String] = []
    ) {
        self.kind = kind
        self.confidence = confidence
        self.groupHints = groupHints
    }
}

public enum ProjectRootCandidateSource: String, Codable, Hashable, Sendable {
    case workingDirectory
    case scriptPath
    case classPath
    case jarPath
    case commandArgument
}

public enum ProjectRootInferenceSource: String, Codable, Hashable, Sendable {
    case packageJSON
    case gitDirectory
    case gradleSettings
    case gradleBuildFile
    case workingDirectoryFallback
    case scriptPathAncestor
    case classpathAncestor
    case jarAncestor
    case commandArgumentAncestor
}

public struct ProjectRootCandidate: Codable, Hashable, Sendable {
    public var path: String
    public var source: ProjectRootCandidateSource

    public init(path: String, source: ProjectRootCandidateSource) {
        self.path = path
        self.source = source
    }
}

public struct ProjectRootInference: Codable, Hashable, Sendable {
    public var rootPath: String
    public var projectName: String
    public var source: ProjectRootInferenceSource
    public var confidence: NamingConfidence
    public var explanation: String

    public init(
        rootPath: String,
        projectName: String,
        source: ProjectRootInferenceSource,
        confidence: NamingConfidence,
        explanation: String
    ) {
        self.rootPath = rootPath
        self.projectName = projectName
        self.source = source
        self.confidence = confidence
        self.explanation = explanation
    }
}

public struct ProjectRootPathStatus: Hashable, Sendable {
    public var exists: Bool
    public var isDirectory: Bool

    public init(exists: Bool, isDirectory: Bool) {
        self.exists = exists
        self.isDirectory = isDirectory
    }
}

public enum RuntimeGroupAnchorKind: String, Codable, Hashable, Sendable {
    case projectRoot
    case javaJar
    case javaMainClass
    case scriptPath
    case task
    case singleton
}

public struct RuntimeGroupAnchor: Codable, Hashable, Sendable {
    public var kind: RuntimeGroupAnchorKind
    public var identifier: String
    public var displayName: String
    public var explanation: String

    public init(
        kind: RuntimeGroupAnchorKind,
        identifier: String,
        displayName: String,
        explanation: String
    ) {
        self.kind = kind
        self.identifier = identifier
        self.displayName = displayName
        self.explanation = explanation
    }

    public var groupID: String {
        "runtime:\(kind.rawValue):\(identifier)"
    }
}

public struct RuntimeProcessAnalysis: Codable, Hashable, Sendable {
    public var stableKey: String
    public var runtimeKind: RuntimeKind
    public var displayName: String
    public var subtitle: String?
    public var namingConfidence: NamingConfidence
    public var projectName: String?
    public var groupHints: [String]
    public var groupAnchor: RuntimeGroupAnchor

    public init(
        stableKey: String,
        runtimeKind: RuntimeKind,
        displayName: String,
        subtitle: String?,
        namingConfidence: NamingConfidence,
        projectName: String?,
        groupHints: [String],
        groupAnchor: RuntimeGroupAnchor
    ) {
        self.stableKey = stableKey
        self.runtimeKind = runtimeKind
        self.displayName = displayName
        self.subtitle = subtitle
        self.namingConfidence = namingConfidence
        self.projectName = projectName
        self.groupHints = groupHints
        self.groupAnchor = groupAnchor
    }
}

public extension RuntimeProcessAnalysis {
    func applying(to process: ProcessSnapshot) -> ProcessSnapshot {
        var presentation = process.presentation
        presentation.displayName = displayName
        presentation.runtimeKind = runtimeKind
        presentation.namingConfidence = namingConfidence
        presentation.projectName = projectName ?? presentation.projectName
        if let subtitle {
            presentation.subtitle = subtitle
        }
        presentation.groupHints = Array(Set(presentation.groupHints + groupHints)).sorted()

        return ProcessSnapshot(
            identity: process.identity,
            metrics: process.metrics,
            presentation: presentation,
            parent: process.parent,
            children: process.children,
            tags: process.tags
        )
    }
}

public struct ShellCommandLineParser: Sendable {
    public init() {}

    public func parse(_ commandLine: String) -> [String] {
        enum QuoteState {
            case none
            case single
            case double
        }

        var arguments: [String] = []
        var current = ""
        var state: QuoteState = .none
        var isEscaping = false

        for scalar in commandLine.unicodeScalars {
            let character = Character(scalar)

            if isEscaping {
                current.append(character)
                isEscaping = false
                continue
            }

            switch character {
            case "\\":
                if state == .single {
                    current.append(character)
                } else {
                    isEscaping = true
                }
            case "\"":
                switch state {
                case .none:
                    state = .double
                case .double:
                    state = .none
                case .single:
                    current.append(character)
                }
            case "'":
                switch state {
                case .none:
                    state = .single
                case .single:
                    state = .none
                case .double:
                    current.append(character)
                }
            case " ", "\t", "\n":
                if state == .none {
                    if !current.isEmpty {
                        arguments.append(current)
                        current.removeAll(keepingCapacity: true)
                    }
                } else {
                    current.append(character)
                }
            default:
                current.append(character)
            }
        }

        if isEscaping {
            current.append("\\")
        }
        if !current.isEmpty {
            arguments.append(current)
        }

        return arguments
    }
}

public final class ProjectRootInferrer: @unchecked Sendable {
    public typealias PathStatusResolver = @Sendable (String) -> ProjectRootPathStatus

    private let lock = NSLock()
    private var cache: [String: ProjectRootInference?] = [:]
    private let pathStatusResolver: PathStatusResolver
    private let maxDepth: Int

    public init(
        maxDepth: Int = 8,
        pathStatusResolver: @escaping PathStatusResolver = ProjectRootInferrer.defaultPathStatus
    ) {
        self.maxDepth = max(maxDepth, 1)
        self.pathStatusResolver = pathStatusResolver
    }

    public func infer(from candidates: [ProjectRootCandidate]) -> ProjectRootInference? {
        var bestMatch: (inference: ProjectRootInference, candidateSource: ProjectRootCandidateSource)?

        for candidate in candidates {
            let cacheKey = "\(candidate.source.rawValue):\(standardizedPath(candidate.path))"

            lock.lock()
            if let cached = cache[cacheKey] {
                lock.unlock()
                if let cached {
                    if let currentBest = bestMatch {
                        if projectRootInferenceRank(for: cached, candidateSource: candidate.source)
                            > projectRootInferenceRank(for: currentBest.inference, candidateSource: currentBest.candidateSource) {
                            bestMatch = (cached, candidate.source)
                        }
                    } else {
                        bestMatch = (cached, candidate.source)
                    }
                }
                continue
            }
            lock.unlock()

            let inference = inferSingle(candidate)

            lock.lock()
            cache[cacheKey] = inference
            lock.unlock()

            if let inference {
                if let currentBest = bestMatch {
                    if projectRootInferenceRank(for: inference, candidateSource: candidate.source)
                        > projectRootInferenceRank(for: currentBest.inference, candidateSource: currentBest.candidateSource) {
                        bestMatch = (inference, candidate.source)
                    }
                } else {
                    bestMatch = (inference, candidate.source)
                }
            }
        }

        return bestMatch?.inference
    }

    private func inferSingle(_ candidate: ProjectRootCandidate) -> ProjectRootInference? {
        let standardizedCandidatePath = standardizedPath(candidate.path)
        guard !standardizedCandidatePath.isEmpty else {
            return nil
        }

        let candidateStatus = pathStatusResolver(standardizedCandidatePath)
        var currentDirectory = searchDirectory(
            for: standardizedCandidatePath,
            status: candidateStatus
        )

        for _ in 0..<maxDepth {
            if let inference = markerInference(in: currentDirectory) {
                return inference
            }

            let parentDirectory = URL(fileURLWithPath: currentDirectory).deletingLastPathComponent().path
            if parentDirectory == currentDirectory {
                break
            }
            currentDirectory = parentDirectory
        }

        return fallbackInference(
            for: standardizedCandidatePath,
            candidateSource: candidate.source,
            candidateStatus: candidateStatus
        )
    }

    private func markerInference(in directoryPath: String) -> ProjectRootInference? {
        let packageJSONPath = NSString.path(withComponents: [directoryPath, "package.json"])
        if pathStatusResolver(packageJSONPath).exists {
            return ProjectRootInference(
                rootPath: directoryPath,
                projectName: URL(fileURLWithPath: directoryPath).lastPathComponent,
                source: .packageJSON,
                confidence: .high,
                explanation: "Grouped by project root inferred from package.json at \(directoryPath)."
            )
        }

        let workspacePath = NSString.path(withComponents: [directoryPath, "pnpm-workspace.yaml"])
        if pathStatusResolver(workspacePath).exists {
            return ProjectRootInference(
                rootPath: directoryPath,
                projectName: URL(fileURLWithPath: directoryPath).lastPathComponent,
                source: .packageJSON,
                confidence: .high,
                explanation: "Grouped by project root inferred from pnpm-workspace.yaml at \(directoryPath)."
            )
        }

        let settingsGradleKTSPath = NSString.path(withComponents: [directoryPath, "settings.gradle.kts"])
        if pathStatusResolver(settingsGradleKTSPath).exists {
            return ProjectRootInference(
                rootPath: directoryPath,
                projectName: URL(fileURLWithPath: directoryPath).lastPathComponent,
                source: .gradleSettings,
                confidence: .high,
                explanation: "Grouped by project root inferred from settings.gradle.kts at \(directoryPath)."
            )
        }

        let settingsGradlePath = NSString.path(withComponents: [directoryPath, "settings.gradle"])
        if pathStatusResolver(settingsGradlePath).exists {
            return ProjectRootInference(
                rootPath: directoryPath,
                projectName: URL(fileURLWithPath: directoryPath).lastPathComponent,
                source: .gradleSettings,
                confidence: .high,
                explanation: "Grouped by project root inferred from settings.gradle at \(directoryPath)."
            )
        }

        let buildGradleKTSPath = NSString.path(withComponents: [directoryPath, "build.gradle.kts"])
        if pathStatusResolver(buildGradleKTSPath).exists {
            return ProjectRootInference(
                rootPath: directoryPath,
                projectName: URL(fileURLWithPath: directoryPath).lastPathComponent,
                source: .gradleBuildFile,
                confidence: .medium,
                explanation: "Grouped by project root inferred from build.gradle.kts at \(directoryPath)."
            )
        }

        let buildGradlePath = NSString.path(withComponents: [directoryPath, "build.gradle"])
        if pathStatusResolver(buildGradlePath).exists {
            return ProjectRootInference(
                rootPath: directoryPath,
                projectName: URL(fileURLWithPath: directoryPath).lastPathComponent,
                source: .gradleBuildFile,
                confidence: .medium,
                explanation: "Grouped by project root inferred from build.gradle at \(directoryPath)."
            )
        }

        let gitDirectoryPath = NSString.path(withComponents: [directoryPath, ".git"])
        if pathStatusResolver(gitDirectoryPath).exists {
            return ProjectRootInference(
                rootPath: directoryPath,
                projectName: URL(fileURLWithPath: directoryPath).lastPathComponent,
                source: .gitDirectory,
                confidence: .medium,
                explanation: "Grouped by project root inferred from .git at \(directoryPath)."
            )
        }

        return nil
    }

    private func fallbackInference(
        for candidatePath: String,
        candidateSource: ProjectRootCandidateSource,
        candidateStatus: ProjectRootPathStatus
    ) -> ProjectRootInference? {
        var fallbackDirectory = searchDirectory(for: candidatePath, status: candidateStatus)

        while isGenericBuildDirectory(fallbackDirectory) {
            let parentDirectory = URL(fileURLWithPath: fallbackDirectory).deletingLastPathComponent().path
            if parentDirectory == fallbackDirectory {
                break
            }
            fallbackDirectory = parentDirectory
        }

        guard
            !fallbackDirectory.isEmpty,
            fallbackDirectory != "/",
            !URL(fileURLWithPath: fallbackDirectory).lastPathComponent.isEmpty
        else {
            return nil
        }

        let source: ProjectRootInferenceSource
        let explanation: String

        switch candidateSource {
        case .workingDirectory:
            source = .workingDirectoryFallback
            explanation = "Grouped by working directory fallback at \(fallbackDirectory)."
        case .scriptPath:
            source = .scriptPathAncestor
            explanation = "Grouped by script-path ancestry at \(fallbackDirectory)."
        case .classPath:
            source = .classpathAncestor
            explanation = "Grouped by classpath ancestry at \(fallbackDirectory)."
        case .jarPath:
            source = .jarAncestor
            explanation = "Grouped by jar-path ancestry at \(fallbackDirectory)."
        case .commandArgument:
            source = .commandArgumentAncestor
            explanation = "Grouped by command-argument ancestry at \(fallbackDirectory)."
        }

        return ProjectRootInference(
            rootPath: fallbackDirectory,
            projectName: URL(fileURLWithPath: fallbackDirectory).lastPathComponent,
            source: source,
            confidence: .low,
            explanation: explanation
        )
    }

    private func searchDirectory(
        for candidatePath: String,
        status: ProjectRootPathStatus
    ) -> String {
        if status.isDirectory {
            return candidatePath
        }
        return URL(fileURLWithPath: candidatePath).deletingLastPathComponent().path
    }

    private func isGenericBuildDirectory(_ path: String) -> Bool {
        let genericNames = Set([
            "build",
            ".build",
            "dist",
            "out",
            "classes",
            "java",
            "main",
            "resources",
            "bin",
            "scripts"
        ])
        return genericNames.contains(URL(fileURLWithPath: path).lastPathComponent.lowercased())
    }

    public static func defaultPathStatus(_ path: String) -> ProjectRootPathStatus {
        var isDirectory = ObjCBool(false)
        let exists = FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
        return ProjectRootPathStatus(exists: exists, isDirectory: isDirectory.boolValue)
    }
}

public struct RuntimeProcessAnalyzer: Sendable {
    private let commandLineParser: ShellCommandLineParser

    public init(commandLineParser: ShellCommandLineParser = ShellCommandLineParser()) {
        self.commandLineParser = commandLineParser
    }

    public func analyze(
        process: ProcessSnapshot,
        launchContext: ProcessLaunchContext? = nil,
        projectRootInferrer: ProjectRootInferrer? = nil
    ) -> RuntimeProcessAnalysis {
        let runtimeContext = RuntimeResolvedLaunchContext(
            launchContext: launchContext,
            parser: commandLineParser
        )
        let classification = classify(process: process, runtimeContext: runtimeContext)
        let projectRoot = projectRootInferrer.flatMap {
            inferProjectRoot(
                for: process,
                runtimeContext: runtimeContext,
                with: $0
            )
        }

        switch classification.kind {
        case .app:
            return makeAppAnalysis(
                process: process,
                classification: classification
            )
        case .browserHelper:
            return makeBrowserHelperAnalysis(
                process: process,
                classification: classification
            )
        case .java:
            return makeJavaAnalysis(
                process: process,
                runtimeContext: runtimeContext,
                classification: classification,
                projectRoot: projectRoot
            )
        case .node:
            return makeNodeAnalysis(
                process: process,
                runtimeContext: runtimeContext,
                classification: classification,
                projectRoot: projectRoot
            )
        case .python:
            return makePythonAnalysis(
                process: process,
                runtimeContext: runtimeContext,
                classification: classification,
                projectRoot: projectRoot
            )
        case .genericCLI:
            return makeGenericCLIAnalysis(
                process: process,
                runtimeContext: runtimeContext,
                classification: classification,
                projectRoot: projectRoot
            )
        case .system:
            return makeSystemAnalysis(
                process: process,
                classification: classification
            )
        case .unknown:
            return makeFallbackAnalysis(
                process: process,
                runtimeKind: .unknown,
                displayName: fallbackDisplayName(for: process),
                subtitle: process.presentation.subtitle,
                confidence: classification.confidence,
                projectName: projectRoot?.projectName,
                groupHints: classification.groupHints,
                groupAnchor: singletonAnchor(for: process, explanation: "No trustworthy runtime anchor was found, so this process stays a singleton.")
            )
        }
    }

    public func classify(
        process: ProcessSnapshot,
        launchContext: ProcessLaunchContext? = nil
    ) -> RuntimeClassification {
        classify(
            process: process,
            runtimeContext: RuntimeResolvedLaunchContext(
                launchContext: launchContext,
                parser: commandLineParser
            )
        )
    }

    private func classify(
        process: ProcessSnapshot,
        runtimeContext: RuntimeResolvedLaunchContext
    ) -> RuntimeClassification {
        let executablePath = process.identity.executablePath.lowercased()
        let basename = process.identity.basename.lowercased()
        let bundleIdentifier = process.identity.bundleIdentifier?.lowercased()
        let arguments = runtimeContext.arguments.map { $0.lowercased() }
        let combinedText = ([process.presentation.displayName, process.presentation.subtitle, process.identity.basename, process.identity.executablePath, bundleIdentifier, runtimeContext.commandLine]
            .compactMap { $0?.lowercased() })
            .joined(separator: " ")

        if isBrowserHelperLike(process: process, combinedText: combinedText) {
            return RuntimeClassification(
                kind: .browserHelper,
                confidence: .high,
                groupHints: ["browser", "helper"]
            )
        }

        if hasAppIdentity(process: process) {
            return RuntimeClassification(
                kind: .app,
                confidence: process.identity.bundleIdentifier == nil ? .high : .certain,
                groupHints: ["application"]
            )
        }

        if isJavaRuntime(executablePath: executablePath, basename: basename, arguments: arguments, combinedText: combinedText) {
            var hints = ["java"]
            if combinedText.contains("gradle") {
                hints.append("gradle")
            }
            if combinedText.contains("spring") {
                hints.append("spring")
            }
            return RuntimeClassification(kind: .java, confidence: .high, groupHints: hints)
        }

        if isNodeRuntime(executablePath: executablePath, basename: basename, arguments: arguments, combinedText: combinedText) {
            var hints = ["node"]
            if let wrapper = detectNodeWrapper(arguments: runtimeContext.arguments) {
                hints.append(wrapper.rawValue)
            }
            return RuntimeClassification(kind: .node, confidence: .high, groupHints: hints)
        }

        if isPythonRuntime(executablePath: executablePath, basename: basename, arguments: arguments) {
            return RuntimeClassification(kind: .python, confidence: .high, groupHints: ["python"])
        }

        if isSystemProcess(process: process, executablePath: executablePath, bundleIdentifier: bundleIdentifier) {
            return RuntimeClassification(kind: .system, confidence: .medium, groupHints: ["system"])
        }

        if !runtimeContext.arguments.isEmpty || runtimeContext.currentWorkingDirectory != nil || !process.identity.executablePath.isEmpty {
            return RuntimeClassification(kind: .genericCLI, confidence: .medium, groupHints: ["cli"])
        }

        return RuntimeClassification(kind: .unknown, confidence: .unknown, groupHints: [])
    }

    private func inferProjectRoot(
        for process: ProcessSnapshot,
        runtimeContext: RuntimeResolvedLaunchContext,
        with inferrer: ProjectRootInferrer
    ) -> ProjectRootInference? {
        var candidates: [ProjectRootCandidate] = []

        if let currentWorkingDirectory = runtimeContext.currentWorkingDirectory {
            candidates.append(ProjectRootCandidate(path: currentWorkingDirectory, source: .workingDirectory))
        }

        for candidate in runtimeArgumentCandidates(for: process, runtimeContext: runtimeContext) {
            candidates.append(candidate)
        }

        guard !candidates.isEmpty else {
            return nil
        }

        return inferrer.infer(from: candidates.uniqued(by: { "\($0.source.rawValue):\($0.path)" }))
    }

    private func runtimeArgumentCandidates(
        for process: ProcessSnapshot,
        runtimeContext: RuntimeResolvedLaunchContext
    ) -> [ProjectRootCandidate] {
        var candidates: [ProjectRootCandidate] = []
        let arguments = runtimeContext.arguments

        if let jarPath = javaJarPath(arguments: arguments) {
            candidates.append(ProjectRootCandidate(
                path: resolveRuntimePath(jarPath, currentWorkingDirectory: runtimeContext.currentWorkingDirectory),
                source: .jarPath
            ))
        }

        if let classPathArgument = javaClasspathArgument(arguments: arguments) {
            for path in classPathArgument.split(separator: ":").map(String.init) where looksLikePath(path) {
                candidates.append(ProjectRootCandidate(
                    path: resolveRuntimePath(path, currentWorkingDirectory: runtimeContext.currentWorkingDirectory),
                    source: .classPath
                ))
            }
        }

        if let scriptPath = directScriptPath(arguments: arguments) {
            candidates.append(ProjectRootCandidate(
                path: resolveRuntimePath(scriptPath, currentWorkingDirectory: runtimeContext.currentWorkingDirectory),
                source: .scriptPath
            ))
        }

        for path in commandArgumentPaths(arguments: arguments) {
            candidates.append(ProjectRootCandidate(
                path: resolveRuntimePath(path, currentWorkingDirectory: runtimeContext.currentWorkingDirectory),
                source: .commandArgument
            ))
        }

        if process.presentation.runtimeKind == .app || hasAppIdentity(process: process) {
            return candidates
        }

        return candidates
    }

    private func makeAppAnalysis(
        process: ProcessSnapshot,
        classification: RuntimeClassification
    ) -> RuntimeProcessAnalysis {
        let explanation = "No runtime-specific grouping was applied because this process is app-backed."
        return makeFallbackAnalysis(
            process: process,
            runtimeKind: .app,
            displayName: fallbackDisplayName(for: process),
            subtitle: process.presentation.subtitle,
            confidence: maxConfidence(process.presentation.namingConfidence, classification.confidence),
            projectName: process.presentation.projectName,
            groupHints: classification.groupHints,
            groupAnchor: singletonAnchor(for: process, explanation: explanation)
        )
    }

    private func makeBrowserHelperAnalysis(
        process: ProcessSnapshot,
        classification: RuntimeClassification
    ) -> RuntimeProcessAnalysis {
        makeFallbackAnalysis(
            process: process,
            runtimeKind: .browserHelper,
            displayName: fallbackDisplayName(for: process),
            subtitle: process.presentation.subtitle,
            confidence: maxConfidence(process.presentation.namingConfidence, classification.confidence),
            projectName: process.presentation.projectName,
            groupHints: classification.groupHints,
            groupAnchor: singletonAnchor(
                for: process,
                explanation: "Browser helpers stay singleton in runtime mode so they are not confused with Node workloads."
            )
        )
    }

    private func makeSystemAnalysis(
        process: ProcessSnapshot,
        classification: RuntimeClassification
    ) -> RuntimeProcessAnalysis {
        makeFallbackAnalysis(
            process: process,
            runtimeKind: .system,
            displayName: fallbackDisplayName(for: process),
            subtitle: process.presentation.subtitle,
            confidence: maxConfidence(process.presentation.namingConfidence, classification.confidence),
            projectName: process.presentation.projectName,
            groupHints: classification.groupHints,
            groupAnchor: singletonAnchor(
                for: process,
                explanation: "System processes stay singleton in runtime mode."
            )
        )
    }

    private func makeJavaAnalysis(
        process: ProcessSnapshot,
        runtimeContext: RuntimeResolvedLaunchContext,
        classification: RuntimeClassification,
        projectRoot: ProjectRootInference?
    ) -> RuntimeProcessAnalysis {
        var hints = classification.groupHints

        if isGradleDaemon(arguments: runtimeContext.arguments) {
            hints.append("daemon")
            return makeFallbackAnalysis(
                process: process,
                runtimeKind: .java,
                displayName: "Gradle Daemon",
                subtitle: projectRoot?.rootPath ?? process.presentation.subtitle,
                confidence: .high,
                projectName: projectRoot?.projectName,
                groupHints: hints,
                groupAnchor: projectRoot.map(projectRootAnchor) ?? RuntimeGroupAnchor(
                    kind: .task,
                    identifier: "gradle-daemon",
                    displayName: "Gradle Daemon",
                    explanation: "Grouped by the Gradle daemon runtime because no project-root anchor was available."
                )
            )
        }

        if let jarPath = javaJarPath(arguments: runtimeContext.arguments) {
            let resolvedJarPath = resolveRuntimePath(
                jarPath,
                currentWorkingDirectory: runtimeContext.currentWorkingDirectory
            )
            let jarName = URL(fileURLWithPath: resolvedJarPath).deletingPathExtension().lastPathComponent
            let displayName = projectRoot.map { humanizeIdentifier($0.projectName) } ?? humanizeIdentifier(jarName)
            let subtitle = projectRoot?.rootPath ?? resolvedJarPath
            let anchor = projectRoot.map(projectRootAnchor) ?? RuntimeGroupAnchor(
                kind: .javaJar,
                identifier: standardizedPath(resolvedJarPath),
                displayName: displayName,
                explanation: "Grouped by launched jar \(standardizedPath(resolvedJarPath))."
            )
            hints.append("jar")

            return makeFallbackAnalysis(
                process: process,
                runtimeKind: .java,
                displayName: displayName,
                subtitle: subtitle,
                confidence: projectRoot == nil ? .high : maxConfidence(.high, projectRoot?.confidence ?? .unknown),
                projectName: projectRoot?.projectName,
                groupHints: hints,
                groupAnchor: anchor
            )
        }

        let mainClass = javaMainClass(arguments: runtimeContext.arguments)
        let isSpring = hasSpringBootSignal(arguments: runtimeContext.arguments, projectRoot: projectRoot)
        if isSpring {
            hints.append("spring")
            let displayName = projectRoot.map { humanizeIdentifier($0.projectName) } ?? "Spring Boot"
            let subtitle = mainClass ?? projectRoot?.rootPath ?? process.presentation.subtitle
            let anchor = projectRoot.map(projectRootAnchor) ?? RuntimeGroupAnchor(
                kind: .task,
                identifier: "spring-boot:\(process.identity.stableKey)",
                displayName: displayName,
                explanation: "Spring Boot launch stayed singleton because no stable project root was available."
            )
            return makeFallbackAnalysis(
                process: process,
                runtimeKind: .java,
                displayName: displayName,
                subtitle: subtitle,
                confidence: .high,
                projectName: projectRoot?.projectName,
                groupHints: hints,
                groupAnchor: anchor
            )
        }

        if let mainClass {
            let mainClassLeaf = mainClass.split(separator: ".").last.map(String.init) ?? mainClass
            let displayName = projectRoot.map { humanizeIdentifier($0.projectName) } ?? humanizeIdentifier(mainClassLeaf)
            let anchor = projectRoot.map(projectRootAnchor) ?? RuntimeGroupAnchor(
                kind: .javaMainClass,
                identifier: mainClass,
                displayName: displayName,
                explanation: "Grouped by Java main class \(mainClass)."
            )
            hints.append("main-class")

            return makeFallbackAnalysis(
                process: process,
                runtimeKind: .java,
                displayName: displayName,
                subtitle: mainClass,
                confidence: projectRoot == nil ? .medium : maxConfidence(.medium, projectRoot?.confidence ?? .unknown),
                projectName: projectRoot?.projectName,
                groupHints: hints,
                groupAnchor: anchor
            )
        }

        if let projectRoot {
            return makeFallbackAnalysis(
                process: process,
                runtimeKind: .java,
                displayName: humanizeIdentifier(projectRoot.projectName),
                subtitle: projectRoot.rootPath,
                confidence: projectRoot.confidence,
                projectName: projectRoot.projectName,
                groupHints: hints,
                groupAnchor: projectRootAnchor(projectRoot)
            )
        }

        return makeFallbackAnalysis(
            process: process,
            runtimeKind: .java,
            displayName: "Java",
            subtitle: runtimeContext.commandLine ?? process.presentation.subtitle,
            confidence: .low,
            projectName: nil,
            groupHints: hints,
            groupAnchor: singletonAnchor(
                for: process,
                explanation: "No stable Java project or artifact anchor was available, so this runtime stays a singleton."
            )
        )
    }

    private func makeNodeAnalysis(
        process: ProcessSnapshot,
        runtimeContext: RuntimeResolvedLaunchContext,
        classification: RuntimeClassification,
        projectRoot: ProjectRootInference?
    ) -> RuntimeProcessAnalysis {
        var hints = classification.groupHints
        let wrapper = detectNodeWrapper(arguments: runtimeContext.arguments)
        let scriptPath = directScriptPath(arguments: runtimeContext.arguments).map {
            resolveRuntimePath($0, currentWorkingDirectory: runtimeContext.currentWorkingDirectory)
        }
        let projectDisplayName = projectRoot.map { humanizeIdentifier($0.projectName) }
        let projectAnchor = projectRoot.map(projectRootAnchor)

        if let binStub = detectNodeBinStub(arguments: runtimeContext.arguments, commandLine: runtimeContext.commandLine) {
            let subcommand = nodeBinStubSubcommand(arguments: runtimeContext.arguments, binStubPath: binStub.binStubPath)
            let displayName = binStubDisplayName(match: binStub, subcommand: subcommand, projectDisplayName: projectDisplayName)

            hints.append("bin-stub")
            if binStub.toolName.lowercased().contains("mcp") || binStub.source == .claudeExtension {
                hints.append("mcp")
            }

            let subtitle: String?
            switch binStub.source {
            case .claudeExtension, .npxCache:
                subtitle = binStub.binStubPath
            case .projectNodeModules:
                subtitle = projectRoot?.rootPath ?? binStub.binStubPath
            }

            return makeFallbackAnalysis(
                process: process,
                runtimeKind: .node,
                displayName: displayName,
                subtitle: subtitle,
                confidence: .high,
                projectName: projectRoot?.projectName,
                groupHints: hints,
                groupAnchor: projectAnchor ?? RuntimeGroupAnchor(
                    kind: .scriptPath,
                    identifier: standardizedPath(binStub.binStubPath),
                    displayName: displayName,
                    explanation: "Grouped by Node bin stub path \(standardizedPath(binStub.binStubPath))."
                )
            )
        }

        if let wrapper {
            hints.append(wrapper.rawValue)
            let wrapperScriptName = nodeWrapperScriptName(wrapper: wrapper, arguments: runtimeContext.arguments)
            let displayName = wrapperDisplayName(
                wrapper: wrapper,
                scriptName: wrapperScriptName,
                projectDisplayName: projectDisplayName
            )
            let subtitle = projectRoot?.rootPath ?? scriptPath ?? runtimeContext.commandLine ?? process.presentation.subtitle
            return makeFallbackAnalysis(
                process: process,
                runtimeKind: .node,
                displayName: displayName,
                subtitle: subtitle,
                confidence: projectRoot == nil ? .high : maxConfidence(.high, projectRoot?.confidence ?? .unknown),
                projectName: projectRoot?.projectName,
                groupHints: hints,
                groupAnchor: projectAnchor ?? scriptPath.map {
                    RuntimeGroupAnchor(
                        kind: .scriptPath,
                        identifier: standardizedPath($0),
                        displayName: displayName,
                        explanation: "Grouped by Node script path \(standardizedPath($0))."
                    )
                } ?? singletonAnchor(
                    for: process,
                    explanation: "No stable Node project or script anchor was available, so this runtime stays a singleton."
                )
            )
        }

        if let scriptPath {
            let displayName = preferredScriptDisplayName(
                scriptPath: scriptPath,
                projectDisplayName: projectDisplayName
            )
            return makeFallbackAnalysis(
                process: process,
                runtimeKind: .node,
                displayName: displayName,
                subtitle: projectRoot?.rootPath ?? standardizedPath(scriptPath),
                confidence: projectRoot == nil ? .medium : maxConfidence(.medium, projectRoot?.confidence ?? .unknown),
                projectName: projectRoot?.projectName,
                groupHints: hints,
                groupAnchor: projectAnchor ?? RuntimeGroupAnchor(
                    kind: .scriptPath,
                    identifier: standardizedPath(scriptPath),
                    displayName: displayName,
                    explanation: "Grouped by Node script path \(standardizedPath(scriptPath))."
                )
            )
        }

        if let projectRoot {
            return makeFallbackAnalysis(
                process: process,
                runtimeKind: .node,
                displayName: humanizeIdentifier(projectRoot.projectName),
                subtitle: projectRoot.rootPath,
                confidence: projectRoot.confidence,
                projectName: projectRoot.projectName,
                groupHints: hints,
                groupAnchor: projectRootAnchor(projectRoot)
            )
        }

        return makeFallbackAnalysis(
            process: process,
            runtimeKind: .node,
            displayName: "Node",
            subtitle: runtimeContext.commandLine ?? process.presentation.subtitle,
            confidence: .low,
            projectName: nil,
            groupHints: hints,
            groupAnchor: singletonAnchor(
                for: process,
                explanation: "No stable Node project or script anchor was available, so this runtime stays a singleton."
            )
        )
    }

    private func makePythonAnalysis(
        process: ProcessSnapshot,
        runtimeContext: RuntimeResolvedLaunchContext,
        classification: RuntimeClassification,
        projectRoot: ProjectRootInference?
    ) -> RuntimeProcessAnalysis {
        let scriptPath = directScriptPath(arguments: runtimeContext.arguments).map {
            resolveRuntimePath($0, currentWorkingDirectory: runtimeContext.currentWorkingDirectory)
        }
        let displayName = scriptPath.map {
            preferredScriptDisplayName(
                scriptPath: $0,
                projectDisplayName: projectRoot.map { humanizeIdentifier($0.projectName) }
            )
        } ?? projectRoot.map { humanizeIdentifier($0.projectName) } ?? "Python"

        return makeFallbackAnalysis(
            process: process,
            runtimeKind: .python,
            displayName: displayName,
            subtitle: projectRoot?.rootPath ?? scriptPath ?? runtimeContext.commandLine ?? process.presentation.subtitle,
            confidence: projectRoot == nil ? .medium : maxConfidence(.medium, projectRoot?.confidence ?? .unknown),
            projectName: projectRoot?.projectName,
            groupHints: classification.groupHints,
            groupAnchor: projectRoot.map(projectRootAnchor) ?? scriptPath.map {
                RuntimeGroupAnchor(
                    kind: .scriptPath,
                    identifier: standardizedPath($0),
                    displayName: displayName,
                    explanation: "Grouped by Python script path \(standardizedPath($0))."
                )
            } ?? singletonAnchor(
                for: process,
                explanation: "No stable Python project or script anchor was available, so this runtime stays a singleton."
            )
        )
    }

    private func makeGenericCLIAnalysis(
        process: ProcessSnapshot,
        runtimeContext: RuntimeResolvedLaunchContext,
        classification: RuntimeClassification,
        projectRoot: ProjectRootInference?
    ) -> RuntimeProcessAnalysis {
        let scriptPath = directScriptPath(arguments: runtimeContext.arguments).map {
            resolveRuntimePath($0, currentWorkingDirectory: runtimeContext.currentWorkingDirectory)
        }
        let displayName = scriptPath.map {
            preferredScriptDisplayName(
                scriptPath: $0,
                projectDisplayName: projectRoot.map { humanizeIdentifier($0.projectName) }
            )
        } ?? projectRoot.map { humanizeIdentifier($0.projectName) } ?? humanizeIdentifier(process.identity.basename)

        return makeFallbackAnalysis(
            process: process,
            runtimeKind: .genericCLI,
            displayName: displayName,
            subtitle: projectRoot?.rootPath ?? scriptPath ?? runtimeContext.commandLine ?? process.presentation.subtitle,
            confidence: projectRoot == nil ? classification.confidence : maxConfidence(classification.confidence, projectRoot?.confidence ?? .unknown),
            projectName: projectRoot?.projectName,
            groupHints: classification.groupHints,
            groupAnchor: projectRoot.map(projectRootAnchor) ?? scriptPath.map {
                RuntimeGroupAnchor(
                    kind: .scriptPath,
                    identifier: standardizedPath($0),
                    displayName: displayName,
                    explanation: "Grouped by script path \(standardizedPath($0))."
                )
            } ?? singletonAnchor(
                for: process,
                explanation: "No trustworthy runtime project or script anchor was found, so this CLI stays a singleton."
            )
        )
    }

    private func makeFallbackAnalysis(
        process: ProcessSnapshot,
        runtimeKind: RuntimeKind,
        displayName: String,
        subtitle: String?,
        confidence: NamingConfidence,
        projectName: String?,
        groupHints: [String],
        groupAnchor: RuntimeGroupAnchor
    ) -> RuntimeProcessAnalysis {
        RuntimeProcessAnalysis(
            stableKey: process.identity.stableKey,
            runtimeKind: runtimeKind,
            displayName: displayName,
            subtitle: subtitle,
            namingConfidence: confidence,
            projectName: projectName,
            groupHints: Array(Set(groupHints)).sorted(),
            groupAnchor: groupAnchor
        )
    }

    private func projectRootAnchor(_ projectRoot: ProjectRootInference) -> RuntimeGroupAnchor {
        RuntimeGroupAnchor(
            kind: .projectRoot,
            identifier: standardizedPath(projectRoot.rootPath),
            displayName: humanizeIdentifier(projectRoot.projectName),
            explanation: projectRoot.explanation
        )
    }

    private func singletonAnchor(for process: ProcessSnapshot, explanation: String) -> RuntimeGroupAnchor {
        RuntimeGroupAnchor(
            kind: .singleton,
            identifier: process.identity.stableKey,
            displayName: fallbackDisplayName(for: process),
            explanation: explanation
        )
    }

    private func fallbackDisplayName(for process: ProcessSnapshot) -> String {
        let candidate = process.presentation.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !candidate.isEmpty {
            return candidate
        }
        return humanizeIdentifier(process.identity.basename)
    }

    private func hasAppIdentity(process: ProcessSnapshot) -> Bool {
        process.identity.bundleIdentifier != nil
            || canonicalAppBundlePath(in: process.identity.executablePath) != nil
            || canonicalAppBundlePath(in: process.presentation.subtitle) != nil
    }

    private func isBrowserHelperLike(process: ProcessSnapshot, combinedText: String) -> Bool {
        guard hasAppIdentity(process: process) else {
            return false
        }
        let browserTokens = ["chrome", "chromium", "firefox", "safari", "arc", "brave", "edge"]
        let helperTokens = ["helper", "renderer", "gpu", "utility", "plugin", "broker", "crashpad"]
        return browserTokens.contains { combinedText.contains($0) }
            && helperTokens.contains { combinedText.contains($0) }
    }

    private func isJavaRuntime(
        executablePath: String,
        basename: String,
        arguments: [String],
        combinedText: String
    ) -> Bool {
        if basename == "java" || basename == "javaw" || basename == "gradle" || basename == "gradlew" {
            return true
        }
        if executablePath.hasSuffix("/java") || executablePath.hasSuffix("/javaw") {
            return true
        }
        if arguments.contains("-jar") || arguments.contains("-cp") || arguments.contains("-classpath") {
            return true
        }
        return combinedText.contains("org.gradle.launcher.daemon")
            || combinedText.contains("gradledaemon")
            || combinedText.contains("spring.boot")
            || combinedText.contains("org.springframework.boot")
    }

    private func isNodeRuntime(
        executablePath: String,
        basename: String,
        arguments: [String],
        combinedText: String
    ) -> Bool {
        let directExecutables = Set([
            "node",
            "nodejs",
            "npm",
            "npx",
            "pnpm",
            "yarn",
            "tsx",
            "ts-node",
            "nodemon",
            "vite",
            "next"
        ])
        if directExecutables.contains(basename) || executablePath.hasSuffix("/node") || executablePath.hasSuffix("/nodejs") {
            return true
        }
        if detectNodeWrapper(arguments: arguments) != nil {
            return true
        }
        return combinedText.contains("npm-cli.js")
            || combinedText.contains("pnpm")
            || combinedText.contains("yarn")
            || combinedText.contains("tsx")
            || combinedText.contains("ts-node")
            || combinedText.contains("nodemon")
            || combinedText.contains("vite")
            || combinedText.contains("next")
    }

    private func isPythonRuntime(
        executablePath: String,
        basename: String,
        arguments: [String]
    ) -> Bool {
        if basename.hasPrefix("python")
            || basename == "pip"
            || basename == "pip3"
            || basename == "poetry"
            || basename == "uv" {
            return true
        }
        if executablePath.contains("/python") || executablePath.hasSuffix("/pip") {
            return true
        }
        return arguments.contains { argument in
            let lowercased = argument.lowercased()
            return lowercased.hasSuffix(".py") || lowercased == "-m"
        }
    }

    private func isSystemProcess(
        process: ProcessSnapshot,
        executablePath: String,
        bundleIdentifier: String?
    ) -> Bool {
        if process.identity.uid == 0 {
            return true
        }
        if let bundleIdentifier, bundleIdentifier.hasPrefix("com.apple.") {
            return executablePath.hasPrefix("/system/")
                || executablePath.hasPrefix("/usr/libexec/")
                || executablePath.hasPrefix("/sbin/")
        }
        return executablePath.hasPrefix("/system/library/")
            || executablePath.hasPrefix("/usr/libexec/")
            || executablePath.hasPrefix("/sbin/")
    }
}

// MARK: - Private helpers (file-level)

private struct RuntimeResolvedLaunchContext {
    var commandLine: String?
    var arguments: [String]
    var currentWorkingDirectory: String?

    init(launchContext: ProcessLaunchContext?, parser: ShellCommandLineParser) {
        if case let .available(commandLine)? = launchContext?.commandLine {
            self.commandLine = commandLine
            self.arguments = parser.parse(commandLine)
        } else {
            self.commandLine = nil
            self.arguments = []
        }

        if case let .available(currentWorkingDirectory)? = launchContext?.currentWorkingDirectory {
            self.currentWorkingDirectory = standardizedPath(currentWorkingDirectory)
        } else {
            self.currentWorkingDirectory = nil
        }
    }
}

private enum NodeWrapper: String {
    case npm
    case pnpm
    case yarn
    case tsx
    case tsNode = "ts-node"
    case nodemon
    case vite
    case next
}

private func detectNodeWrapper(arguments: [String]) -> NodeWrapper? {
    for argument in arguments.map({ $0.lowercased() }) {
        if argument.contains("npm-cli.js") || argument == "npm" {
            return .npm
        }
        if argument.contains("pnpm") {
            return .pnpm
        }
        if argument.contains("yarn") {
            return .yarn
        }
        if argument.contains("tsx") {
            return .tsx
        }
        if argument.contains("ts-node") {
            return .tsNode
        }
        if argument.contains("nodemon") {
            return .nodemon
        }
        if argument == "vite" || argument.hasSuffix("/vite") {
            return .vite
        }
        if argument == "next" || argument.hasSuffix("/next") {
            return .next
        }
    }
    return nil
}

private func nodeWrapperScriptName(wrapper: NodeWrapper, arguments: [String]) -> String? {
    let lowercasedArguments = arguments.map { $0.lowercased() }

    switch wrapper {
    case .npm:
        if let runIndex = lowercasedArguments.firstIndex(of: "run"), lowercasedArguments.indices.contains(runIndex + 1) {
            return arguments[runIndex + 1]
        }
    case .pnpm, .yarn:
        let flagsWithValues = Set(["--dir", "--prefix", "-c", "-C"])
        var shouldSkipNextValue = false

        for index in arguments.indices.dropFirst() {
            let token = lowercasedArguments[index]
            if shouldSkipNextValue {
                shouldSkipNextValue = false
                continue
            }
            if flagsWithValues.contains(token) {
                shouldSkipNextValue = true
                continue
            }
            if token.hasPrefix("-") {
                continue
            }
            if token.contains(wrapper.rawValue) {
                continue
            }
            if isNodeRuntimeExecutableArgument(arguments[index]) {
                continue
            }
            if token.hasSuffix(".cjs") || token.hasSuffix(".mjs") || token.hasSuffix(".js") {
                continue
            }
            return arguments[index]
        }
    case .tsx, .tsNode, .nodemon, .vite, .next:
        break
    }

    return nil
}

private func wrapperDisplayName(
    wrapper: NodeWrapper,
    scriptName: String?,
    projectDisplayName: String?
) -> String {
    let wrapperName: String
    switch wrapper {
    case .npm:
        wrapperName = "NPM"
    case .pnpm:
        wrapperName = "PNPM"
    case .yarn:
        wrapperName = "Yarn"
    case .tsx:
        wrapperName = "TSX"
    case .tsNode:
        wrapperName = "ts-node"
    case .nodemon:
        wrapperName = "Nodemon"
    case .vite:
        wrapperName = "Vite"
    case .next:
        wrapperName = "Next"
    }

    if let scriptName, !scriptName.isEmpty {
        return "\(wrapperName) \(humanizeIdentifier(scriptName))"
    }
    if let projectDisplayName {
        return projectDisplayName
    }
    return wrapperName
}

// MARK: - Node bin stub detection

private struct NodeBinStubMatch {
    var toolName: String
    var binStubPath: String
    var source: NodeBinStubSource
}

private enum NodeBinStubSource {
    case claudeExtension
    case npxCache
    case projectNodeModules
}

private func detectNodeBinStub(arguments: [String], commandLine: String?) -> NodeBinStubMatch? {
    // Claude Extension paths contain spaces ("Application Support", "Claude Extensions")
    // that get split by the shell parser, so check the raw command line first.
    if let commandLine, let range = commandLine.range(of: "/Claude Extensions/") {
        let afterExtensions = commandLine[range.upperBound...]
        let extensionId = String(afterExtensions.prefix(while: { $0 != "/" }))
        if !extensionId.isEmpty {
            let toolName = claudeExtensionToolName(from: extensionId)
            return NodeBinStubMatch(toolName: toolName, binStubPath: commandLine, source: .claudeExtension)
        }
    }

    for argument in arguments.dropFirst() {
        if argument.hasPrefix("-") { continue }
        if isNodeRuntimeExecutableArgument(argument) { continue }

        if argument.contains("/_npx/"), argument.contains("/node_modules/") {
            if let toolName = extractNpxToolName(from: argument) {
                return NodeBinStubMatch(toolName: toolName, binStubPath: argument, source: .npxCache)
            }
        }

        if let range = argument.range(of: "/node_modules/.bin/") {
            let toolName = String(argument[range.upperBound...])
            if !toolName.isEmpty, !toolName.contains("/") {
                return NodeBinStubMatch(toolName: toolName, binStubPath: argument, source: .projectNodeModules)
            }
        }
    }
    return nil
}

private func claudeExtensionToolName(from extensionId: String) -> String {
    guard extensionId.hasPrefix("ant.dir.") else {
        return extensionId
    }
    let withoutPrefix = String(extensionId.dropFirst("ant.dir.".count))
    let segments = withoutPrefix.split(separator: ".")
    guard segments.count >= 3 else {
        return segments.last.map(String.init) ?? extensionId
    }
    return segments.dropFirst(2).joined(separator: "-")
}

private func extractNpxToolName(from path: String) -> String? {
    if let binRange = path.range(of: "/node_modules/.bin/") {
        let toolName = String(path[binRange.upperBound...])
        if !toolName.isEmpty, !toolName.contains("/") {
            return toolName
        }
    }

    if let nmRange = path.range(of: "/node_modules/") {
        let afterNM = path[nmRange.upperBound...]
        let packageName = String(afterNM.prefix(while: { $0 != "/" }))
        if !packageName.isEmpty, packageName != ".bin", !packageName.hasPrefix("@") {
            return packageName
        }
        if packageName.hasPrefix("@") {
            let rest = afterNM.dropFirst(packageName.count)
            if rest.hasPrefix("/") {
                let scopedName = String(rest.dropFirst().prefix(while: { $0 != "/" }))
                if !scopedName.isEmpty {
                    return scopedName
                }
            }
        }
    }
    return nil
}

private func nodeBinStubSubcommand(arguments: [String], binStubPath: String) -> String? {
    guard let stubIndex = arguments.firstIndex(of: binStubPath) else { return nil }
    let nextIndex = stubIndex + 1
    guard arguments.indices.contains(nextIndex) else { return nil }
    let candidate = arguments[nextIndex]
    if candidate.hasPrefix("-") { return nil }
    let knownSubcommands = Set(["dev", "build", "start", "serve", "preview", "generate", "test", "lint"])
    return knownSubcommands.contains(candidate.lowercased()) ? candidate : nil
}

private func binStubDisplayName(
    match: NodeBinStubMatch,
    subcommand: String?,
    projectDisplayName: String?
) -> String {
    var name = humanizeIdentifier(match.toolName)

    if match.source == .claudeExtension, !name.uppercased().hasSuffix("MCP") {
        name += " MCP"
    }

    if let subcommand, match.source == .projectNodeModules {
        name += " \(humanizeIdentifier(subcommand))"
    }

    return name
}

private func preferredScriptDisplayName(
    scriptPath: String,
    projectDisplayName: String?
) -> String {
    let scriptName = URL(fileURLWithPath: scriptPath).deletingPathExtension().lastPathComponent
    let genericScriptNames = Set(["index", "main", "app", "server", "dev-server", "dev", "start"])
    if let projectDisplayName, genericScriptNames.contains(scriptName.lowercased()) {
        return projectDisplayName
    }
    return humanizeIdentifier(scriptName)
}

private func javaJarPath(arguments: [String]) -> String? {
    guard let jarIndex = arguments.firstIndex(of: "-jar"), arguments.indices.contains(jarIndex + 1) else {
        return nil
    }
    return arguments[jarIndex + 1].trimmingCharacters(in: .whitespacesAndNewlines)
}

private func javaClasspathArgument(arguments: [String]) -> String? {
    guard let classPathIndex = arguments.firstIndex(where: { $0 == "-cp" || $0 == "-classpath" }),
          arguments.indices.contains(classPathIndex + 1) else {
        return nil
    }
    return arguments[classPathIndex + 1]
}

private func javaMainClass(arguments: [String]) -> String? {
    var index = 1
    while index < arguments.count {
        let token = arguments[index]
        if token == "-cp" || token == "-classpath" || token == "-jar" || token == "--class-path" {
            index += 2
            continue
        }
        if token.hasPrefix("-D") || token.hasPrefix("-X") || token.hasPrefix("-agent") || token.hasPrefix("--add-") {
            index += 1
            continue
        }
        if token.hasPrefix("-") {
            index += 1
            continue
        }
        return token
    }
    return nil
}

private func isGradleDaemon(arguments: [String]) -> Bool {
    arguments.contains { argument in
        let lowercased = argument.lowercased()
        return lowercased.contains("org.gradle.launcher.daemon.bootstrap.gradledaemon")
            || lowercased.contains("gradledaemon")
    }
}

private func hasSpringBootSignal(arguments: [String], projectRoot: ProjectRootInference?) -> Bool {
    if projectRoot?.projectName.lowercased().contains("spring") == true {
        return true
    }

    return arguments.contains { argument in
        let lowercased = argument.lowercased()
        return lowercased.contains("spring.boot")
            || lowercased.contains("org.springframework.boot")
            || lowercased.contains("bootrun")
    }
}

private func directScriptPath(arguments: [String]) -> String? {
    let ignoredExtensions = Set([".js", ".mjs", ".cjs", ".ts", ".tsx", ".py", ".rb"])
    for argument in arguments.dropFirst() {
        if argument.hasPrefix("-") {
            continue
        }
        let trimmedArgument = argument.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowercased = trimmedArgument.lowercased()
        if lowercased.contains("npm-cli.js")
            || lowercased.contains("pnpm")
            || lowercased.contains("yarn")
            || lowercased.contains("tsx")
            || lowercased.contains("ts-node")
            || lowercased.contains("nodemon")
            || lowercased == "run" {
            continue
        }
        if ignoredExtensions.contains(where: { lowercased.hasSuffix($0) }) {
            return trimmedArgument
        }
    }
    return nil
}

private func commandArgumentPaths(arguments: [String]) -> [String] {
    let pathLikeFlags = Set(["--dir", "--prefix", "-p"])
    var paths: [String] = []

    for (index, argument) in arguments.enumerated() {
        if pathLikeFlags.contains(argument), arguments.indices.contains(index + 1) {
            paths.append(arguments[index + 1].trimmingCharacters(in: .whitespacesAndNewlines))
            continue
        }
        if looksLikePath(argument) {
            paths.append(argument.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    return paths
}

private func looksLikePath(_ value: String) -> Bool {
    value.hasPrefix("/")
        || value.hasPrefix("./")
        || value.hasPrefix("../")
        || value.hasSuffix(".jar")
        || value.hasSuffix(".js")
        || value.hasSuffix(".mjs")
        || value.hasSuffix(".cjs")
        || value.hasSuffix(".ts")
        || value.hasSuffix(".tsx")
        || value.hasSuffix(".py")
        || value.hasSuffix(".rb")
}

private func projectRootInferenceRank(
    for inference: ProjectRootInference,
    candidateSource: ProjectRootCandidateSource
) -> (Int, Int, Int, Int, String) {
    let inferenceSourceScore: Int
    switch inference.source {
    case .packageJSON:
        inferenceSourceScore = 90
    case .gradleSettings:
        inferenceSourceScore = 85
    case .gradleBuildFile:
        inferenceSourceScore = 75
    case .workingDirectoryFallback:
        inferenceSourceScore = 65
    case .scriptPathAncestor:
        inferenceSourceScore = 55
    case .classpathAncestor:
        inferenceSourceScore = 50
    case .jarAncestor:
        inferenceSourceScore = 45
    case .commandArgumentAncestor:
        inferenceSourceScore = 40
    case .gitDirectory:
        inferenceSourceScore = 20
    }

    let candidateSourceScore: Int
    switch candidateSource {
    case .workingDirectory:
        candidateSourceScore = 40
    case .scriptPath:
        candidateSourceScore = 35
    case .classPath:
        candidateSourceScore = 30
    case .jarPath:
        candidateSourceScore = 25
    case .commandArgument:
        candidateSourceScore = 20
    }

    return (
        inferenceSourceScore,
        candidateSourceScore,
        Int((inference.confidence.value * 100).rounded()),
        URL(fileURLWithPath: inference.rootPath).pathComponents.count,
        inference.rootPath
    )
}

private func isNodeRuntimeExecutableArgument(_ value: String) -> Bool {
    let lowercased = value.lowercased()
    return lowercased == "node"
        || lowercased == "nodejs"
        || lowercased.hasSuffix("/node")
        || lowercased.hasSuffix("/nodejs")
}

private func resolveRuntimePath(_ value: String, currentWorkingDirectory: String?) -> String {
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
        return ""
    }
    guard !trimmed.hasPrefix("/") else {
        return standardizedPath(trimmed)
    }
    guard let currentWorkingDirectory, !currentWorkingDirectory.isEmpty else {
        return trimmed
    }
    return standardizedPath(
        URL(fileURLWithPath: trimmed, relativeTo: URL(fileURLWithPath: currentWorkingDirectory)).path
    )
}

private func humanizeIdentifier(_ value: String) -> String {
    let trimmed = value
        .trimmingCharacters(in: .whitespacesAndNewlines)
        .replacingOccurrences(of: ".app", with: "")
        .replacingOccurrences(of: ".jar", with: "")

    guard !trimmed.isEmpty else {
        return "Unknown"
    }

    let pattern = "([a-z0-9])([A-Z])"
    let camelSplit = trimmed.replacingOccurrences(
        of: pattern,
        with: "$1 $2",
        options: .regularExpression
    )
    let separatorNormalized = camelSplit.replacingOccurrences(
        of: "[_\\-\\.]+",
        with: " ",
        options: .regularExpression
    )
    let knownTokens: [String: String] = [
        "api": "API",
        "cli": "CLI",
        "cpu": "CPU",
        "devtools": "Devtools",
        "esbuild": "esbuild",
        "gpu": "GPU",
        "gradle": "Gradle",
        "java": "Java",
        "jar": "Jar",
        "main": "Main",
        "mcp": "MCP",
        "node": "Node",
        "npm": "NPM",
        "nuxt": "Nuxt",
        "pdf": "PDF",
        "pnpm": "PNPM",
        "python": "Python",
        "repo": "Repo",
        "spring": "Spring",
        "tsx": "TSX",
        "ts": "TS",
        "ui": "UI",
        "vite": "Vite"
    ]

    return separatorNormalized
        .split(separator: " ")
        .map { component in
            let lowercased = component.lowercased()
            if let mapped = knownTokens[lowercased] {
                return mapped
            }
            return lowercased.prefix(1).uppercased() + lowercased.dropFirst()
        }
        .joined(separator: " ")
}

private func canonicalAppBundlePath(in candidate: String?) -> String? {
    guard let candidate, !candidate.isEmpty else {
        return nil
    }

    let components = URL(fileURLWithPath: candidate).standardized.pathComponents
    guard let appIndex = components.firstIndex(where: { $0.hasSuffix(".app") }) else {
        return nil
    }

    return NSString.path(withComponents: Array(components.prefix(appIndex + 1)))
}

private func maxConfidence(_ lhs: NamingConfidence, _ rhs: NamingConfidence) -> NamingConfidence {
    lhs.value >= rhs.value ? lhs : rhs
}

private func standardizedPath(_ value: String) -> String {
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
        return ""
    }
    return URL(fileURLWithPath: trimmed).standardizedFileURL.path
}

private extension Array {
    func uniqued<Key: Hashable>(by keyPath: (Element) -> Key) -> [Element] {
        var seenKeys: Set<Key> = []
        return filter { element in
            seenKeys.insert(keyPath(element)).inserted
        }
    }
}
