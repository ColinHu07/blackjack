import Foundation

public enum CardRank: String, Codable, CaseIterable, Sendable {
  case ace = "A"
  case two = "2"
  case three = "3"
  case four = "4"
  case five = "5"
  case six = "6"
  case seven = "7"
  case eight = "8"
  case nine = "9"
  case ten = "10"
  case jack = "J"
  case queen = "Q"
  case king = "K"

  var hardValue: Int {
    switch self {
    case .ace: 1
    case .two: 2
    case .three: 3
    case .four: 4
    case .five: 5
    case .six: 6
    case .seven: 7
    case .eight: 8
    case .nine: 9
    case .ten, .jack, .queen, .king: 10
    }
  }

  var dealerValue: Int { self == .ace ? 11 : hardValue }
}

public struct CardObservation: Codable, Equatable, Sendable {
  public let rank: CardRank
  public let suit: String
  public let confidence: Double

  public init(rank: CardRank, suit: String, confidence: Double) {
    self.rank = rank
    self.suit = suit
    self.confidence = confidence
  }
}

public struct TableDetection: Codable, Equatable, Sendable {
  public let playerCards: [CardObservation]
  public let dealerUpCard: CardObservation?
  public let dealerVisibleCards: [CardObservation]
  public let overallConfidence: Double
  public let warnings: [String]

  enum CodingKeys: String, CodingKey {
    case playerCards = "player_cards"
    case dealerUpCard = "dealer_up_card"
    case dealerVisibleCards = "dealer_visible_cards"
    case overallConfidence = "overall_confidence"
    case warnings
  }

  public init(
    playerCards: [CardObservation],
    dealerUpCard: CardObservation?,
    dealerVisibleCards: [CardObservation],
    overallConfidence: Double,
    warnings: [String]
  ) {
    self.playerCards = playerCards
    self.dealerUpCard = dealerUpCard
    self.dealerVisibleCards = dealerVisibleCards
    self.overallConfidence = overallConfidence
    self.warnings = warnings
  }

  public func strategySignature() -> String {
    let player = playerCards.map(\.rank.rawValue).sorted().joined(separator: ",")
    return "\(player)|\(dealerUpCard?.rank.rawValue ?? "?")"
  }

  public func isUsable(minimumConfidence: Double = 0.72) -> Bool {
    guard
      playerCards.count >= 2,
      let dealerUpCard,
      overallConfidence >= minimumConfidence,
      dealerUpCard.confidence >= minimumConfidence
    else { return false }
    return playerCards.allSatisfy { $0.confidence >= minimumConfidence }
  }

  public var playerLabel: String {
    playerCards.map(\.rank.rawValue).joined(separator: " ")
  }
}

