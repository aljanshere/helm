/// Every feature's command table, merged once at launch. Root search reads it, so no feature adds a branch there.
public struct CommandRegistry: Sendable {
    public let commands: [CommandID: Command]

    public init(tables: [[Command]]) {
        commands = Dictionary(tables.joined().map { ($0.id, $0) }) { first, _ in
            preconditionFailure("two commands share the id \(first.id.raw)")
        }
    }
}
