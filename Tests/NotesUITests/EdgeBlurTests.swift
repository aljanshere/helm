import CoreGraphics
import Foundation
@testable import NotesUI
import Testing

@MainActor
struct EdgeBlurTests {
    /// Alpha per mask row for a 200 pt layer whose bands end 80 pt from the top and 72 pt from the bottom.
    private func maskAlpha() throws -> [UInt8] {
        let filter = try #require(VariableBlur.filter(height: 200, top: 80, bottom: 72, radius: 4))
        let value = try #require(filter.value(forKey: "inputMaskImage") as AnyObject?)
        #expect(CFGetTypeID(value) == CGImage.typeID)
        // swiftlint:disable:next force_cast
        let bytes = try #require((value as! CGImage).dataProvider?.data as Data?)
        return bytes.enumerated().filter { $0.offset % 4 == 3 }.map(\.element)
    }

    @Test func blursFullyAtEachEdgeAndNotBetweenTheBands() throws {
        let alpha = try maskAlpha()
        #expect(alpha.count == 200)
        #expect(alpha[0] == 253)
        #expect(alpha[40] == 126)
        #expect(alpha[80 ... 127].allSatisfy { $0 == 0 })
        #expect(alpha[199] == 253)
    }
}
