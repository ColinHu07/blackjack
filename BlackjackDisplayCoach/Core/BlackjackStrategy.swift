import Foundation

public enum BlackjackAction: String, Equatable, Sendable {
  case hit = "Hit"
  case stand = "Stand"
  case double = "Double"
  case split = "Split"
  case surrender = "Surrender"
}

public struct TableRules: Equatable, Sendable {
  public var dealerHitsSoft17: Bool
  public var doubleAfterSplit: Bool
  public var lateSurrender: Bool

  public init(
    dealerHitsSoft17: Bool = false,
    doubleAfterSplit: Bool = true,
    lateSurrender: Bool = true
  ) {
    self.dealerHitsSoft17 = dealerHitsSoft17
    self.doubleAfterSplit = doubleAfterSplit
    self.lateSurrender = lateSurrender
  }
}

public struct HandValue: Equatable, Sendable {
  public let total: Int
  public let isSoft: Bool
  public let isBlackjack: Bool

  public init(total: Int, isSoft: Bool, isBlackjack: Bool) {
    self.total = total
    self.isSoft = isSoft
    self.isBlackjack = isBlackjack
  }

  public var label: String {
    if isBlackjack { return "Blackjack" }
    if total > 21 { return "Bust \(total)" }
    return "\(isSoft ? "Soft" : "Hard") \(total)"
  }
}

public struct Recommendation: Equatable, Sendable {
  public let action: BlackjackAction
  public let handValue: HandValue
  public let reason: String
}

/// Total-dependent basic strategy for 4-8 decks, dealer peek, and double on any first two cards.
public enum BlackjackStrategy {
  public static func recommend(
    cards: [CardRank],
    dealerUpCard: CardRank,
    rules: TableRules
  ) throws -> Recommendation {
    guard cards.count >= 2 else { throw StrategyError.insufficientCards }

    let hand = evaluate(cards)
    let dealer = dealerUpCard.dealerValue
    let twoCards = cards.count == 2
    let pair = twoCards && cards[0] == cards[1]

    if hand.total > 21 {
      return recommendation(.stand, hand, "The hand is already bust; no further play is available.")
    }
    if hand.isBlackjack {
      return recommendation(.stand, hand, "A natural blackjack needs no action.")
    }
    if hand.total == 21 {
      return recommendation(.stand, hand, "Stand on 21.")
    }

    if
      pair,
      cards[0] == .eight,
      dealer == 11,
      rules.dealerHitsSoft17,
      rules.lateSurrender
    {
      return recommendation(.surrender, hand, "H17 late-surrender exception: 8,8 vs dealer ace.")
    }

    if pair, let action = pairAction(cards[0], dealer: dealer, das: rules.doubleAfterSplit) {
      let reason: String
      if action == .stand {
        reason = "Stand with \(cards[0].rawValue),\(cards[0].rawValue) against dealer \(dealerLabel(dealer))."
      } else {
        reason = "Split \(cards[0].rawValue)s against dealer \(dealerLabel(dealer))\(rules.doubleAfterSplit ? " under DAS rules" : "")."
      }
      return recommendation(action, hand, reason)
    }

    if twoCards, rules.lateSurrender, shouldSurrender(hand, dealer: dealer, rules: rules) {
      return recommendation(
        .surrender,
        hand,
        "Late surrender loses half the wager and is better than playing this matchup out."
      )
    }

    if hand.isSoft {
      return softRecommendation(hand, dealer: dealer, canDouble: twoCards, h17: rules.dealerHitsSoft17)
    }
    return hardRecommendation(hand, dealer: dealer, canDouble: twoCards, h17: rules.dealerHitsSoft17)
  }

  public static func evaluate(_ cards: [CardRank]) -> HandValue {
    var total = cards.reduce(0) { $0 + $1.hardValue }
    let hasAce = cards.contains(.ace)
    let isSoft = hasAce && total + 10 <= 21
    if isSoft { total += 10 }
    let isBlackjack = cards.count == 2 && total == 21 && hasAce
    return HandValue(total: total, isSoft: isSoft, isBlackjack: isBlackjack)
  }

  private static func pairAction(_ rank: CardRank, dealer: Int, das: Bool) -> BlackjackAction? {
    switch rank {
    case .ace, .eight:
      .split
    case .ten, .jack, .queen, .king:
      .stand
    case .nine:
      ((2...6).contains(dealer) || dealer == 8 || dealer == 9) ? .split : .stand
    case .seven:
      (2...7).contains(dealer) ? .split : nil
    case .six:
      ((3...6).contains(dealer) || (das && dealer == 2)) ? .split : nil
    case .four:
      (das && (dealer == 5 || dealer == 6)) ? .split : nil
    case .two, .three:
      ((4...7).contains(dealer) || (das && (dealer == 2 || dealer == 3))) ? .split : nil
    case .five:
      nil
    }
  }

  private static func shouldSurrender(_ hand: HandValue, dealer: Int, rules: TableRules) -> Bool {
    guard !hand.isSoft else { return false }
    if hand.total == 16, dealer == 9 || dealer == 10 || dealer == 11 { return true }
    if hand.total == 15, dealer == 10 { return true }
    return rules.dealerHitsSoft17 && dealer == 11 && (hand.total == 15 || hand.total == 17)
  }

  private static func softRecommendation(
    _ hand: HandValue,
    dealer: Int,
    canDouble: Bool,
    h17: Bool
  ) -> Recommendation {
    switch hand.total {
    case 20...:
      return recommendation(.stand, hand, "Always stand on soft 20 or more.")
    case 19:
      if h17, dealer == 6, canDouble {
        return recommendation(.double, hand, "H17 exception: double soft 19 against dealer 6.")
      }
      return recommendation(.stand, hand, "Stand on soft 19.")
    case 18:
      let doubleMatch = (3...6).contains(dealer) || (h17 && dealer == 2)
      if doubleMatch, canDouble {
        return recommendation(.double, hand, "Double soft 18 against this dealer upcard.")
      }
      if (2...8).contains(dealer) {
        return recommendation(.stand, hand, "Stand is the fallback for soft 18 in this matchup.")
      }
      return recommendation(.hit, hand, "Hit soft 18 against dealer 9, 10, or ace.")
    case 17:
      return doubleOrHit(hand, matches: (3...6).contains(dealer), canDouble: canDouble)
    case 15, 16:
      return doubleOrHit(hand, matches: (4...6).contains(dealer), canDouble: canDouble)
    case 13, 14:
      return doubleOrHit(hand, matches: dealer == 5 || dealer == 6, canDouble: canDouble)
    default:
      return recommendation(.hit, hand, "Hit low soft totals.")
    }
  }

  private static func hardRecommendation(
    _ hand: HandValue,
    dealer: Int,
    canDouble: Bool,
    h17: Bool
  ) -> Recommendation {
    switch hand.total {
    case 17...:
      return recommendation(.stand, hand, "Always stand on hard 17 or more.")
    case 13...16:
      return (2...6).contains(dealer)
        ? recommendation(.stand, hand, "Stand while the dealer is in a weak 2-6 range.")
        : recommendation(.hit, hand, "Hit against the dealer's strong upcard.")
    case 12:
      return (4...6).contains(dealer)
        ? recommendation(.stand, hand, "Stand on hard 12 against dealer 4-6.")
        : recommendation(.hit, hand, "Hit hard 12 outside dealer 4-6.")
    case 11:
      return doubleOrHit(hand, matches: dealer != 11 || h17, canDouble: canDouble)
    case 10:
      return doubleOrHit(hand, matches: (2...9).contains(dealer), canDouble: canDouble)
    case 9:
      return doubleOrHit(hand, matches: (3...6).contains(dealer), canDouble: canDouble)
    default:
      return recommendation(.hit, hand, "Always hit hard 8 or less.")
    }
  }

  private static func doubleOrHit(
    _ hand: HandValue,
    matches: Bool,
    canDouble: Bool
  ) -> Recommendation {
    if matches, canDouble {
      return recommendation(.double, hand, "Double this favorable two-card matchup.")
    }
    return recommendation(.hit, hand, "Hit when doubling is unavailable or not favored.")
  }

  private static func recommendation(
    _ action: BlackjackAction,
    _ hand: HandValue,
    _ reason: String
  ) -> Recommendation {
    Recommendation(action: action, handValue: hand, reason: reason)
  }

  private static func dealerLabel(_ dealer: Int) -> String {
    dealer == 11 ? "A" : String(dealer)
  }
}

public enum StrategyError: Error, Equatable {
  case insufficientCards
}
