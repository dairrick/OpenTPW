import Foundation

/// Anything that can persist a GameState. The app uses `FileSaveStore`; a future
/// cloud sync can implement this protocol (state carries deviceID, updatedAt and
/// saveGeneration for conflict resolution).
public protocol SaveStore {
    func load() -> SaveLoadResult
    func save(_ state: GameState) throws
    func deleteAll()
}

public enum SaveLoadOutcome: Equatable {
    case newGame
    case loaded
    case migrated(from: Int)
    case recoveredFromBackup
    case startedFreshAfterCorruption
}

public struct SaveLoadResult {
    public var state: GameState?
    public var outcome: SaveLoadOutcome
}

public enum SaveError: Error, Equatable {
    /// Refused: the file on disk has a newer generation (would lose progress).
    case staleGeneration(onDisk: Int, incoming: Int)
}

/// JSON file persistence. Adapted from the original Good Boy Empire SaveManager:
/// versioned envelope + migrations, atomic writes, a backup copy after every good
/// load, and a damaged save is moved aside (never deleted) before the backup is
/// tried. Added here: a generation guard so a fresh/reset state can never
/// silently overwrite real progress.
public final class FileSaveStore: SaveStore {
    public static let currentSchemaVersion = 3

    struct Envelope: Codable {
        var schemaVersion: Int
        var gameVersion: String
        var savedAt: Date
        var state: GameState
    }

    public let directory: URL
    public let gameVersion: String
    public var saveURL: URL { directory.appendingPathComponent("save.json") }
    public var backupURL: URL { directory.appendingPathComponent("save.backup.json") }
    private let fileManager = FileManager.default
    /// Highest generation known to be on disk (from the last load or save).
    private var knownGeneration: Int = -1

    public init(directory: URL, gameVersion: String = "dev") {
        self.directory = directory
        self.gameVersion = gameVersion
    }

    public func load() -> SaveLoadResult {
        guard fileManager.fileExists(atPath: saveURL.path) else {
            return SaveLoadResult(state: nil, outcome: .newGame)
        }
        if let data = try? Data(contentsOf: saveURL), let decoded = decode(data) {
            try? data.write(to: backupURL, options: .atomic)
            knownGeneration = decoded.state.saveGeneration
            let outcome: SaveLoadOutcome = decoded.version == Self.currentSchemaVersion ? .loaded : .migrated(from: decoded.version)
            return SaveLoadResult(state: decoded.state, outcome: outcome)
        }
        quarantine(saveURL)
        if let data = try? Data(contentsOf: backupURL), let decoded = decode(data) {
            knownGeneration = decoded.state.saveGeneration
            return SaveLoadResult(state: decoded.state, outcome: .recoveredFromBackup)
        }
        knownGeneration = -1
        return SaveLoadResult(state: nil, outcome: .startedFreshAfterCorruption)
    }

    func decode(_ data: Data) -> (state: GameState, version: Int)? {
        guard var json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        let version = (json["schemaVersion"] as? Int) ?? 0
        guard version <= Self.currentSchemaVersion else { return nil }
        var step = version
        while step < Self.currentSchemaVersion {
            guard let migrate = Self.migrations[step] else { return nil }
            json = migrate(json)
            step += 1
        }
        guard JSONSerialization.isValidJSONObject(json),
              let migrated = try? JSONSerialization.data(withJSONObject: json),
              let envelope = try? Self.decoder.decode(Envelope.self, from: migrated) else { return nil }
        return (envelope.state, version)
    }

    /// Each entry upgrades the JSON from version N to N+1.
    static let migrations: [Int: ([String: Any]) -> [String: Any]] = [
        0: { old in
            ["schemaVersion": 1, "gameVersion": "0.0",
             "savedAt": Date().timeIntervalSince1970, "state": old]
        },
        // v0.1 -> v0.2: businesses run on their own and dogs manage by specialty.
        // Progress is kept; the guide restarts (its steps changed) and the player
        // is asked to pick and name their first dog on next launch.
        1: { old in
            var env = old
            env["schemaVersion"] = 2
            if var state = env["state"] as? [String: Any] {
                state["schemaVersion"] = 2
                state["tutorialStep"] = 0
                env["state"] = state
            }
            return env
        },
        // v0.2 -> v0.3: individually owned dogs. The kennel is built from the
        // starter and recruited dogs by `IdleSimulation.normalize` on load.
        2: { old in
            var env = old
            env["schemaVersion"] = 3
            if var state = env["state"] as? [String: Any] {
                state["schemaVersion"] = 3
                env["state"] = state
            }
            return env
        }
    ]

    public func save(_ state: GameState) throws {
        if state.saveGeneration < knownGeneration {
            throw SaveError.staleGeneration(onDisk: knownGeneration, incoming: state.saveGeneration)
        }
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let envelope = Envelope(schemaVersion: Self.currentSchemaVersion, gameVersion: gameVersion,
                                savedAt: Date(), state: state)
        let data = try Self.encoder.encode(envelope)
        try data.write(to: saveURL, options: .atomic)
        knownGeneration = state.saveGeneration
    }

    /// Explicit, intentional reset (debug panel / settings). Clears the guard.
    public func deleteAll() {
        try? fileManager.removeItem(at: saveURL)
        try? fileManager.removeItem(at: backupURL)
        knownGeneration = -1
    }

    private func quarantine(_ url: URL) {
        let stamp = Int(Date().timeIntervalSince1970)
        try? fileManager.moveItem(at: url, to: directory.appendingPathComponent("save.corrupt-\(stamp).json"))
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        e.dateEncodingStrategy = .secondsSince1970
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return d
    }()

    public static func prettyJSON(_ state: GameState) -> String {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        guard let data = try? e.encode(state) else { return "(could not encode)" }
        return String(decoding: data, as: UTF8.self)
    }
}
