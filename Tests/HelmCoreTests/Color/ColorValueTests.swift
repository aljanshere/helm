import Testing
import HelmCore

struct ColorValueTests {
    @Test func readsLongHexAndPrintsEveryForm() throws {
        let color = try #require(ColorValue("#4fa3f8"))
        #expect(color == ColorValue(red: 79, green: 163, blue: 248))
        #expect(color.hex == "#4FA3F8")
        #expect(color.rgb == "rgb(79, 163, 248)")
        #expect(color.hsl == "hsl(210, 92%, 64%)")
    }

    @Test func expandsShortHex() throws {
        #expect(try #require(ColorValue("#fff")).hex == "#FFFFFF")
        #expect(try #require(ColorValue("#F0a")) == ColorValue(red: 0xFF, green: 0x00, blue: 0xAA))
    }

    @Test func readsHexAlpha() throws {
        let color = try #require(ColorValue("#4FA3F880"))
        #expect(color.alpha == 0x80)
        #expect(color.hex == "#4FA3F880")
        #expect(color.rgb == "rgba(79, 163, 248, 0.5)")
        #expect(color.hsl == "hsla(210, 92%, 64%, 0.5)")
    }

    @Test func treatsOpaqueHexAlphaAsOpaque() throws {
        #expect(try #require(ColorValue("#4FA3F8FF")).hex == "#4FA3F8")
    }

    @Test func readsRGBAndRGBA() throws {
        #expect(ColorValue("rgb(79, 163, 248)") == ColorValue(red: 79, green: 163, blue: 248))
        #expect(ColorValue("  RGB(0,0,0)  ") == ColorValue(red: 0, green: 0, blue: 0))
        let translucent = try #require(ColorValue("rgba(255, 99, 99, 0.25)"))
        #expect(translucent == ColorValue(red: 255, green: 99, blue: 99, alpha: 64))
        #expect(translucent.hex == "#FF636340")
        #expect(ColorValue("rgba(1, 2, 3, 1)")?.hex == "#010203")
        #expect(ColorValue("rgba(1, 2, 3, 0)")?.alpha == 0)
    }

    @Test func readsHSL() throws {
        #expect(try #require(ColorValue("hsl(210, 100%, 50%)")).hex == "#0080FF")
        #expect(try #require(ColorValue("hsl(0, 100%, 50%)")).hex == "#FF0000")
        #expect(try #require(ColorValue("hsl(360, 100%, 50%)")).hex == "#FF0000")
        #expect(try #require(ColorValue("hsl(120, 100%, 25%)")).hex == "#008000")
        #expect(try #require(ColorValue("hsl(300, 50%, 50%)")).hex == "#BF40BF")
        #expect(try #require(ColorValue("hsl(0, 0%, 100%)")).hex == "#FFFFFF")
    }

    @Test(arguments: [
        ("#FF0000", "hsl(0, 100%, 50%)"),
        ("#00FF00", "hsl(120, 100%, 50%)"),
        ("#FF00FF", "hsl(300, 100%, 50%)"),
        ("#808080", "hsl(0, 0%, 50%)"),
        ("#000000", "hsl(0, 0%, 0%)")
    ])
    func printsHSL(hex: String, hsl: String) throws {
        #expect(try #require(ColorValue(hex)).hsl == hsl)
    }

    @Test func readsHSLA() throws {
        let color = try #require(ColorValue("hsla(0, 100%, 50%, 0.25)"))
        #expect(color == ColorValue(red: 255, green: 0, blue: 0, alpha: 64))
    }

    @Test(arguments: Array(stride(from: 0, through: 255, by: 1)))
    func readsBackEveryPrintedForm(alpha: Int) throws {
        for channel in stride(from: 0, through: 255, by: 17) {
            let color = ColorValue(red: UInt8(channel), green: UInt8(255 - channel), blue: UInt8(channel / 2),
                                   alpha: UInt8(alpha))
            #expect(ColorValue(color.hex) == color)
            #expect(ColorValue(color.rgb) == color)
            // HSL prints whole numbers, so the read-back color matches only to that precision.
            let fromHSL = try #require(ColorValue(color.hsl))
            #expect(fromHSL.alpha == color.alpha)
            #expect(fromHSL.hsl == color.hsl)
        }
    }

    @Test(arguments: ["#ggg", "#12345g", "#ff", "#ffff", "#fffff", "#fffffff", "#fffffffff", "fff", "#+ff",
                      "#-ff", "#+fffff", "#-fffff", "#", "", "#４fa"])
    func rejectsBadHex(_ text: String) {
        #expect(ColorValue(text) == nil)
    }

    @Test(arguments: ["rgb(256, 0, 0)", "rgb(-1, 0, 0)", "rgb(+1, 0, 0)", "rgb(1.5, 0, 0)", "rgb(1, 2)",
                      "rgb(1, 2, 3, 0.5)", "rgb(1, 2, 3", "rgb(1, , 3)", "rgba(1, 2, 3)", "rgba(1, 2, 3, 1.1)",
                      "rgba(1, 2, 3, -0.1)", "rgba(1, 2, 3, nan)", "rgba(1, 2, 3, 1e0)"])
    func rejectsBadRGB(_ text: String) {
        #expect(ColorValue(text) == nil)
    }

    @Test(arguments: ["hsl(361, 50%, 50%)", "hsl(0, 101%, 50%)", "hsl(0, 50%, 101%)", "hsl(0, 50, 50%)",
                      "hsl(0, 50%, 50)", "hsl(-10, 50%, 50%)", "hsl(0, 50%)", "hsl(0, 50%, 50%, 1)",
                      "hsla(0, 50%, 50%)", "hsla(0, 50%, 50%, 1.1)", "hsl(x, 50%, 50%)"])
    func rejectsBadHSL(_ text: String) {
        #expect(ColorValue(text) == nil)
    }

    @Test(arguments: ["4FA3F8 notes", "red", "#4FA3F8 x", "rgb"])
    func rejectsOtherQueries(_ text: String) {
        #expect(ColorValue(text) == nil)
    }

    @Test func roundsAndClampsSampledChannels() {
        #expect(ColorValue(unitRed: 1, green: 0.388, blue: 0.3901) == ColorValue(red: 255, green: 99, blue: 99))
        #expect(ColorValue(unitRed: 1.07, green: -0.02, blue: 0.5) == ColorValue(red: 255, green: 0, blue: 128))
    }

    @Test func rejectsAPlainWordInUnderAMicrosecond() {
        let runs = 100_000
        let clock = ContinuousClock()
        var parsed = 0
        let elapsed = clock.measure {
            for _ in 0..<runs where ColorValue("calendar") != nil { parsed += 1 }
        }
        #expect(parsed == 0)
        #expect(elapsed / runs < .microseconds(1))
    }
}
