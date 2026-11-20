import Testing
@testable import HelmCore

struct PickerModelTests {
    private let options = [
        PickerOption(value: "all", title: "All Types"),
        PickerOption(value: "text", title: "Text Only", group: 1),
        PickerOption(value: "image", title: "Images Only", group: 1),
        PickerOption(value: "email", title: "Emails Only", group: 1)
    ]

    @Test func opensOnTheCurrentValue() {
        #expect(PickerModel(options: options, selected: "image").highlightedValue == "image")
        #expect(PickerModel(options: options, selected: "gone").highlightedValue == "all")
        #expect(PickerModel<String>(options: [], selected: nil).highlightedValue == nil)
    }

    @Test func typingKeepsMatchingOptions() {
        var model = PickerModel(options: options, selected: "all")
        model.setQuery("im")
        #expect(model.shown.map(\.value) == ["image"])
        #expect(model.highlightedValue == "image")
        model.setQuery("ONLY")
        #expect(model.shown.map(\.value) == ["text", "image", "email"])
        model.setQuery("zzz")
        #expect(model.shown.isEmpty)
        #expect(model.highlightedValue == nil)
    }

    @Test func theHighlightStaysOnAnOptionTheQueryKeeps() {
        var model = PickerModel(options: options, selected: "email")
        model.setQuery("only")
        #expect(model.highlightedValue == "email")
    }

    @Test func arrowsStopAtTheEnds() {
        var model = PickerModel(options: options, selected: "all")
        model.move(by: -1)
        #expect(model.highlightedValue == "all")
        model.move(by: 2)
        #expect(model.highlightedValue == "image")
        model.move(by: 10)
        #expect(model.highlightedValue == "email")
        model.highlight(1)
        #expect(model.highlightedValue == "text")
        model.highlight(9)
        #expect(model.highlightedValue == "text")
    }

    @Test func escapeClearsTheQueryBeforeClosing() {
        var model = PickerModel(options: options, selected: "all")
        model.setQuery("te")
        let cleared = model.clearQuery()
        #expect(cleared)
        #expect(model.shown.count == options.count)
        let clearedAgain = model.clearQuery()
        #expect(!clearedAgain)
    }

    @Test func clearingANoMatchQueryHighlightsTheCurrentValueAgain() {
        var model = PickerModel(options: options, selected: "email")
        model.setQuery("zzz")
        #expect(model.highlightedValue == nil)
        _ = model.clearQuery()
        #expect(model.highlightedValue == "email")
    }
}
