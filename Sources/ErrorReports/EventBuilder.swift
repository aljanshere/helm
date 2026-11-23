import Foundation

/// What every report says about the running Helm and the Mac, with nothing that names the user or the Mac.
public struct AppInfo: Sendable, Equatable {
    public let version: String
    public let build: String
    public let commit: String
    public let osVersion: String
    public let environment: String
    public let executable: String

    public init(version: String, build: String, commit: String, osVersion: String, environment: String,
                executable: String) {
        self.version = version
        self.build = build
        self.commit = commit
        self.osVersion = osVersion
        self.environment = environment
        self.executable = executable
    }

    public var release: String { "helm@\(version)+\(commit)" }

    public static func current(bundle: Bundle = .main) -> AppInfo {
        let info = bundle.infoDictionary ?? [:]
        let system = ProcessInfo.processInfo.operatingSystemVersion
        let identifier = bundle.bundleIdentifier ?? ""
        return AppInfo(
            version: info["CFBundleShortVersionString"] as? String ?? "0",
            build: info["CFBundleVersion"] as? String ?? "0",
            commit: info["HelmCommit"] as? String ?? "unknown",
            osVersion: "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)",
            environment: identifier.hasPrefix("com.aljan.helm.verify") ? "verify" : "production",
            executable: bundle.executableURL?.lastPathComponent ?? "Helm"
        )
    }
}

/// Builds the Sentry event JSON that Bugsink reads, and the envelope it travels in.
public enum EventBuilder {
    static let maxFrames = 200

    public static func event(_ report: ErrorReport, app: AppInfo, id: UUID, date: Date) -> Data {
        let frames = report.frames.prefix(maxFrames).reversed().map { frame($0, executable: app.executable) }
        let message = Scrubber.scrub(report.message)
        let main: [String: Any] = [
            "type": report.errors.first?.type ?? defaultType[report.kind, default: "Error"],
            "value": message,
            "mechanism": ["type": report.kind.rawValue, "handled": report.kind != .crash],
            "stacktrace": ["frames": Array(frames)]
        ]
        let chained = report.errors.reversed().map {
            ["type": $0.type, "value": Scrubber.scrub($0.value)] as [String: Any]
        }
        var event: [String: Any] = [
            "event_id": hex(id),
            "timestamp": date.timeIntervalSince1970,
            "platform": "cocoa",
            "level": report.level.rawValue,
            "logger": report.kind.rawValue,
            "release": report.release ?? app.release,
            "environment": app.environment,
            // Bugsink fails to digest an event without `sdk`.
            "sdk": ["name": "helm.error-reports", "version": "1.0.0"],
            "message": ["formatted": message],
            "exception": ["values": chained + [main]],
            "tags": report.tags.merging(["kind": report.kind.rawValue, "commit": app.commit]) { $1 },
            "contexts": [
                "os": ["name": "macOS", "version": app.osVersion],
                "app": ["app_version": app.version, "app_build": app.build, "app_identifier": "helm"]
            ]
        ]
        if report.kind == .log || report.kind == .toast, let site = report.frames.first {
            // One issue per call site, whatever numbers a log line holds; notes toasts share one site, so their text
            // tells them apart.
            event["fingerprint"] = [report.kind.rawValue, "\(site.file ?? site.image):\(site.line ?? 0)"]
                + (report.kind == .toast ? [message] : [])
        }
        // Every value is a string, number, bool, array, or dictionary, so encoding cannot fail.
        return (try? JSONSerialization.data(withJSONObject: event, options: .sortedKeys)) ?? Data()
    }

    public static func envelope(event: Data, id: UUID, dsn: DSN, sentAt: Date) -> Data {
        let header: [String: Any] = [
            "event_id": hex(id), "dsn": dsn.string, "sent_at": ISO8601DateFormatter().string(from: sentAt)
        ]
        let item: [String: Any] = ["type": "event", "length": event.count, "content_type": "application/json"]
        var data = (try? JSONSerialization.data(withJSONObject: header, options: .sortedKeys)) ?? Data()
        data.append(0x0A)
        data.append((try? JSONSerialization.data(withJSONObject: item, options: .sortedKeys)) ?? Data())
        data.append(0x0A)
        data.append(event)
        data.append(0x0A)
        return data
    }

    private static let defaultType: [ErrorReport.Kind: String] = [
        .log: "LoggedError", .toast: "FailureToast", .crash: "Crash", .hang: "AppHang"
    ]

    private static func frame(_ frame: ErrorReport.Frame, executable: String) -> [String: Any] {
        var json: [String: Any] = [
            "function": frame.function, "package": frame.image, "in_app": frame.file != nil || frame.image == executable
        ]
        if let address = frame.address { json["instruction_addr"] = "0x" + String(address, radix: 16) }
        if let file = frame.file { json["filename"] = file }
        if let line = frame.line { json["lineno"] = line }
        return json
    }

    private static func hex(_ id: UUID) -> String {
        id.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    }
}

/// A Sentry DSN, `https://<key>@<host>/<project>`.
public struct DSN: Sendable, Equatable {
    public let string: String
    public let key: String
    public let envelopeURL: URL

    public init?(_ string: String) {
        guard let url = URL(string: string), let key = url.user, !key.isEmpty, let host = url.host,
              let scheme = url.scheme, scheme == "https" || scheme == "http" else { return nil }
        let project = url.lastPathComponent
        guard !project.isEmpty, project != "/" else { return nil }
        let port = url.port.map { ":\($0)" } ?? ""
        guard let envelope = URL(string: "\(scheme)://\(host)\(port)/api/\(project)/envelope/") else { return nil }
        self.string = string
        self.key = key
        envelopeURL = envelope
    }
}
