import ErrorReports
import Foundation
@testable import HelmCore
import Testing

private typealias Tag = ErrorReport.Tag

struct LineShapeTests {
    @Test func aMalformedLinesShapeNamesItsTypeAndFieldsButNoValue() {
        let line = Data(#"{"type":"system","subtype":"status","event":"ui.render","text":"my secret reply"}"#.utf8)
        let shape = lineShape(line)
        #expect(shape == [Tag("line_type", LineType.system), Tag("line_subtype", LineType.status)])
        #expect(!"\(shape)".contains("secret"))
    }

    @Test func aLineThatIsNotAJSONObjectSaysSo() {
        #expect(lineShape(Data("{\"type\":".utf8)) == [Tag("line_type", LineType.notAJSONObject)])
    }

    @Test func aTypeHelmDoesNotKnowIsSentAsOther() {
        let line = Data(#"{"type":"Canary7731","subtype":"my secret reply","event":{"type":"Canary7731"}}"#.utf8)
        #expect(lineShape(line) == [
            Tag("line_type", LineType.other), Tag("line_subtype", LineType.other),
            Tag("line_event_type", LineType.other)
        ])
    }
}
