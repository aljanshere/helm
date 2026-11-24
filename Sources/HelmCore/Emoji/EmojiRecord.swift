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

    /// The SF Symbol in front of the category in the filter menu.
    public var symbol: String {
        switch self {
        case .smileysAndEmotion: "face.smiling"
        case .peopleAndBody: "person"
        case .animalsAndNature: "pawprint"
        case .foodAndDrink: "mug"
        case .travelAndPlaces: "airplane"
        case .activities: "gamecontroller"
        case .objects: "lightbulb"
        case .symbols: "heart"
        case .flags: "flag"
        case .arrows: "arrow.left.arrow.right"
        case .math: "plus.forwardslash.minus"
        case .currency: "dollarsign.circle"
        case .keys: "command"
        }
    }
}

public struct EmojiRecord: Equatable, Codable, Sendable {
    public let value: String
    public let name: String
    public let keywords: [String]
    public let category: EmojiCategory
    /// Place in Unicode's emoji frequency ranking, 0 most used; nil when the ranking omits it.
    public let rank: Int?

    public init(value: String, name: String, keywords: [String], category: EmojiCategory, rank: Int? = nil) {
        self.value = value
        self.name = name
        self.keywords = keywords
        self.category = category
        self.rank = rank
    }

    public var itemID: ItemID { ItemID("emoji:\(value)") }
}
