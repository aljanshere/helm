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

    /// A scroll moves the text under a still pointer: the box now under it lights, and a press on a box read before
    /// the scroll still toggles that box.
    @Test func aScrollLightsTheBoxThatMovesUnderTheStillPointer() throws {
        let view = editor((1...40).map { "- [ ] task \($0)" }.joined(separator: "\n"))
        let scrollView = NotesEditor.scrollView(for: view)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: .borderless, backing: .buffered,
            defer: false
        )
        window.contentView = scrollView
        window.displayIfNeeded()
        view.setSelectedRange(NSRange(location: 0, length: 0))
        view.scrollRangeToVisible(view.selectedRange())
        window.displayIfNeeded()
        let clip = scrollView.contentView
        let manager = view.textLayoutManager!
        var frames: [NSRect] = []
        manager.enumerateTextLayoutFragments(from: manager.documentRange.location, options: .ensuresLayout) {
            frames.append($0.layoutFragmentFrame)
            return frames.count < 3
        }
        let origin = view.textContainerOrigin
        let second = NSPoint(x: origin.x + frames[1].minX - 4, y: origin.y + frames[1].minY + 4)
        let third = NSPoint(x: second.x, y: second.y + frames[2].minY - frames[1].minY)
        let boxes = view.taskBoxElements()
        let move = try #require(NSEvent.mouseEvent(
            with: .mouseMoved, location: view.convert(second, to: nil), modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0
        ))
        view.mouseMoved(with: move)
        #expect(view.taskHover.box?.gutter == view.taskBox(at: second)?.gutter)
        clip.scroll(to: NSPoint(x: 0, y: clip.bounds.minY + third.y - second.y))
        let lit = try #require(view.taskHover.box)
        #expect(lit.gutter == view.taskBox(at: third)?.gutter)
        #expect(lit.gutter != view.taskBox(at: second)?.gutter)
        #expect(boxes[1].accessibilityPerformPress())
        #expect(Bridge.toMarkdown(view.textStorage!).hasPrefix("- [ ] task 1\n- [x] task 2\n- [ ] task 3"))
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
