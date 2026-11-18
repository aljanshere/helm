// Port of the Tauri clone's ui.ts zoom (the target app notes-zoom: 0.75–2, step 0.05, rounded to 2 decimals).
public enum Zoom {
    public static let `default` = 1.0
    public static let minimum = 0.75
    public static let maximum = 2.0
    static let step = 0.05

    public static func clamp(_ zoom: Double?) -> Double {
        guard let zoom, zoom.isFinite else { return `default` }
        return min(max(zoom, minimum), maximum)
    }

    public static func next(_ zoom: Double) -> Double {
        clamp(((zoom + step) * 100).rounded() / 100)
    }

    public static func previous(_ zoom: Double) -> Double {
        clamp(((zoom - step) * 100).rounded() / 100)
    }
}
