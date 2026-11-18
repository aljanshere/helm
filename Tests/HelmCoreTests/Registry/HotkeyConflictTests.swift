import GRDB
import Testing
@testable import HelmCore

@MainActor
struct HotkeyConflictTests {
    private let repository: PreferencesRepository
    private let calculator = ItemID("app:com.apple.calculator")
    private let chess = ItemID("app:com.apple.Chess")
    private let launcher = KeyCombo("ctrl+opt+cmd+f19")
    private let calculatorKeys = KeyCombo("ctrl+opt+cmd+f17")

    init() throws {
        let database = try DatabaseQueue()
        try Migrations.migrator.migrate(database)
        repository = try PreferencesRepository(database)
        try repository.save([ItemPreferences(item: calculator, hotkey: calculatorKeys)])
    }

    @Test func aFreeComboHasNoOwner() throws {
        let free = try #require(KeyCombo("ctrl+opt+cmd+f16"))
        #expect(repository.owner(of: free, excluding: chess, launcher: launcher) == nil)
    }

    @Test func aComboAnotherItemHoldsNamesThatItem() throws {
        let combo = try #require(calculatorKeys)
        #expect(repository.owner(of: combo, excluding: chess, launcher: launcher) == .item(calculator))
    }

    @Test func anItemDoesNotConflictWithItsOwnHotkey() throws {
        let combo = try #require(calculatorKeys)
        #expect(repository.owner(of: combo, excluding: calculator, launcher: launcher) == nil)
    }

    @Test func theLauncherHotkeyConflicts() throws {
        let combo = try #require(launcher)
        #expect(repository.owner(of: combo, excluding: chess, launcher: launcher) == .launcher)
    }

    @Test func theLauncherHotkeyCannotTakeAnItemsCombo() throws {
        let combo = try #require(calculatorKeys)
        #expect(repository.owner(of: combo, excluding: nil, launcher: nil) == .item(calculator))
        let free = try #require(KeyCombo("ctrl+opt+cmd+f16"))
        #expect(repository.owner(of: free, excluding: nil, launcher: nil) == nil)
    }
}
