import Foundation
@testable import HelmCore
import Testing

struct LineShapeTests {
    @Test func aMalformedLinesShapeNamesItsTypeAndFieldsButNoValue() {
        let line = Data(#"{"type":"system","subtype":"status","event":"ui.render","text":"my secret reply"}"#.utf8)
        let shape = lineShape(line)
        #expect(shape == ["line_type": "system", "line_subtype": "status", "line_fields": "event,subtype,text,type"])
        #expect(!shape.values.contains { $0.contains("secret") })
    }

    @Test func aLineThatIsNotAJSONObjectSaysSo() {
        #expect(lineShape(Data("{\"type\":".utf8)) == ["line_shape": "not_a_json_object"])
    }
}
