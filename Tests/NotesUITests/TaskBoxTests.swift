import AppKit
import NotesCore
import Testing
@testable import NotesUI

@MainActor
struct TaskBoxTests {
    private func editor(_ markdown: String) -> NotesTextView {
        let view = NotesTextView()
        view.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
        view.textStorage!.setAttributedString(Bridge.fromMarkdown(markdown, zoom: 1))
        view.textLayoutManager!.textViewportLayoutController.layoutViewport()
        return view
    }

    /// The pointer over a task's gutter lights its box, and the tooltip names what a click does, also after one.
    @Test func hoverOnATaskGutterNamesWhatAClickDoes() throws {
        let view = editor("- [ ] task")
        let manager = view.textLayoutManager!
        let frame = try #require(manager.textLayoutFragment(for: manager.documentRange.location)).layoutFragmentFrame
        let origin = view.textContainerOrigin
        let box = NSPoint(x: origin.x + frame.minX - 4, y: origin.y + frame.minY + 4)
        let tooltip = {
            view.taskHover.tip.map { view.taskHover.view(view, stringForToolTip: $0, point: box, userData: nil) }
        }
        view.updateTaskHover(at: NSPoint(x: origin.x + frame.minX + 4, y: origin.y + frame.midY))
        #expect(view.taskHover.box == nil)
        view.updateTaskHover(at: box)
        #expect(tooltip() == "Mark as Done")
        #expect(view.toggleTask(at: box))
        #expect(tooltip() == "Mark as Not Done")
        view.updateTaskHover(at: nil)
        #expect(view.taskHover.box == nil)
        #expect(tooltip() == nil)
    }

    /// VoiceOver reads each task's box as a check box with the click's name, and a press toggles it.
    @Test func eachTaskBoxIsACheckBoxThatAPressToggles() {
        let view = editor("- [ ] a\n- [x] b")
        let boxes = (view.accessibilityChildren() ?? []).compactMap { $0 as? NSAccessibilityElement }
            .filter { $0.accessibilityRole() == .checkBox }
        #expect(boxes.map { $0.accessibilityHelp() } == ["Mark as Done", "Mark as Not Done"])
        #expect(boxes.map { $0.accessibilityValue() as? Int } == [0, 1])
        #expect(boxes.first?.accessibilityPerformPress() == true)
        #expect(Bridge.toMarkdown(view.textStorage!) == "- [x] a\n- [x] b")
    }
}
