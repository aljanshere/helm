import GRDB
import Testing
@testable import HelmCore

@MainActor
struct PreferencesRepositoryTests {
    private let database: DatabaseQueue
    private let calculator = ItemID("app:com.apple.calculator")
    private let chess = ItemID("app:com.apple.Chess")
    private let notes = ItemID("app:com.apple.Notes")

    init() throws {
        database = try DatabaseQueue()
        try Migrations.migrator.migrate(database, upTo: "quicklinks_v1")
    }

    @Test func everyFieldRoundTripsThroughANewRepository() throws {
        let saved = ItemPreferences(
            item: calculator, alias: Alias("cc"), hotkey: KeyCombo("ctrl+opt+cmd+f17"), favoriteOrder: 2.5,
            isEnabled: false, fallbackOrder: 1
        )
        try PreferencesRepository(database).save([saved])
        #expect(try PreferencesRepository(database)[calculator] == saved)
    }

    @Test func removeFreesTheAliasAndHotkeyForAnotherItem() throws {
        let hotkey = KeyCombo("ctrl+opt+cmd+f17")
        let repository = try PreferencesRepository(database)
        try repository.save([ItemPreferences(item: calculator, alias: Alias("cc"), hotkey: hotkey)])
        try repository.remove(calculator)
        #expect(repository[calculator] == ItemPreferences(item: calculator))
        try repository.save([ItemPreferences(item: chess, alias: Alias("cc"), hotkey: hotkey)])
        #expect(try PreferencesRepository(database).all.keys.sorted { $0.raw < $1.raw } == [chess])
    }

    @Test func anItemWithNoRowReadsAsEnabledWithNothingSet() throws {
        #expect(try PreferencesRepository(database)[chess] == ItemPreferences(item: chess))
    }

    @Test func newFavoritesGoToTheEndAndToggleOff() throws {
        let repository = try PreferencesRepository(database)
        try repository.toggleFavorite(calculator)
        try repository.toggleFavorite(chess)
        try repository.toggleFavorite(notes)
        #expect(repository.favorites == [calculator, chess, notes])

        try repository.toggleFavorite(chess)
        #expect(try PreferencesRepository(database).favorites == [calculator, notes])
    }

    @Test func movingAFavoriteSwapsItWithItsNeighborAndStopsAtTheEnds() throws {
        let repository = try PreferencesRepository(database)
        let all: Set = [calculator, chess, notes]
        for item in [calculator, chess, notes] { try repository.toggleFavorite(item) }

        #expect(try repository.moveFavorite(notes, by: -1, among: all))
        #expect(repository.favorites == [calculator, notes, chess])
        #expect(try repository.moveFavorite(notes, by: -1, among: all))
        #expect(repository.favorites == [notes, calculator, chess])
        #expect(try !repository.moveFavorite(notes, by: -1, among: all))
        #expect(try repository.moveFavorite(calculator, by: 1, among: all))
        #expect(try PreferencesRepository(database).favorites == [notes, chess, calculator])
        #expect(try !repository.moveFavorite(calculator, by: 1, among: all))
    }

    @Test func movingAFavoriteSkipsHiddenFavorites() throws {
        let repository = try PreferencesRepository(database)
        for item in [calculator, chess, notes] { try repository.toggleFavorite(item) }
        let visible: Set = [calculator, notes]

        #expect(try repository.moveFavorite(notes, by: -1, among: visible))
        #expect(repository.favorites.filter(visible.contains) == [notes, calculator])
        #expect(try !repository.moveFavorite(notes, by: -1, among: visible))
        #expect(try repository.moveFavorite(notes, by: 1, among: visible))
        #expect(repository.favorites.filter(visible.contains) == [calculator, notes])
        #expect(try !repository.moveFavorite(notes, by: 1, among: visible))
        #expect(try !repository.moveFavorite(chess, by: 1, among: visible))
    }

    @Test func aSecondItemCannotTakeAnAliasThatIsInUse() throws {
        let repository = try PreferencesRepository(database)
        try repository.save([ItemPreferences(item: calculator, alias: Alias("cc"))])

        #expect(throws: DatabaseError.self) { try repository.save([ItemPreferences(item: chess, alias: Alias("cc"))]) }
        #expect(repository[chess].alias == nil)
        #expect(try PreferencesRepository(database)[calculator].alias == Alias("cc"))
    }

    @Test func aSecondItemCannotTakeAHotkeyThatIsInUseUntilTheOwnerDropsIt() throws {
        let repository = try PreferencesRepository(database)
        let combo = KeyCombo("ctrl+opt+cmd+f17")
        try repository.save([ItemPreferences(item: calculator, hotkey: combo)])

        #expect(throws: DatabaseError.self) { try repository.save([ItemPreferences(item: chess, hotkey: combo)]) }
        #expect(try PreferencesRepository(database)[calculator].hotkey == combo)

        try repository.save([ItemPreferences(item: calculator), ItemPreferences(item: chess, hotkey: combo)])
        let reopened = try PreferencesRepository(database)
        #expect(reopened[calculator].hotkey == nil)
        #expect(reopened[chess].hotkey == combo)
    }

    @Test func disablingKeepsTheAliasAndReEnablingRestoresTheItem() throws {
        let repository = try PreferencesRepository(database)
        try repository.save([ItemPreferences(item: chess, alias: Alias("ch"), isEnabled: false)])
        #expect(try PreferencesRepository(database)[chess].isEnabled == false)

        var preferences = repository[chess]
        preferences.isEnabled = true
        try repository.save([preferences])
        #expect(try PreferencesRepository(database)[chess] == ItemPreferences(item: chess, alias: Alias("ch")))
    }

    @Test func aNewFallbackGoesLastAndAReorderSurvivesARelaunch() throws {
        let repository = try PreferencesRepository(database)
        for item in [calculator, chess, notes] { try repository.setFallback(true, for: item) }
        func order(_ repository: PreferencesRepository) -> [ItemID] {
            repository.all.values.compactMap { preferences in preferences.fallbackOrder.map { (preferences.item, $0) } }
                .sorted { $0.1 < $1.1 }.map(\.0)
        }
        #expect(order(repository) == [calculator, chess, notes])

        try repository.orderFallbacks([notes, calculator, chess])
        try repository.setFallback(false, for: chess)
        #expect(try order(PreferencesRepository(database)) == [notes, calculator])
    }
}
