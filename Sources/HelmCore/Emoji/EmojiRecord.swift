public enum EmojiCategory: String, CaseIterable, Codable, Sendable {
    case smileysAndEmotion = "Smileys & Emotion"
    case peopleAndBody = "People & Body"
    case animalsAndNature = "Animals & Nature"
    case foodAndDrink = "Food & Drink"
    case travelAndPlaces = "Travel & Places"
    case activities = "Activities"
    case objects = "Objects"
    case symbols = "Symbols"
    case flags = "Flags"
    case arrows = "Arrows"
    case math = "Math"
    case currency = "Currency"
    case keys = "Keys"
}

public struct EmojiRecord: Equatable, Codable, Sendable {
    public let value: String
    public let name: String
    public let keywords: [String]
    public let category: EmojiCategory

    public init(value: String, name: String, keywords: [String], category: EmojiCategory) {
        self.value = value
        self.name = name
        self.keywords = keywords
        self.category = category
    }

    public var itemID: ItemID { ItemID("emoji:\(value)") }
}
