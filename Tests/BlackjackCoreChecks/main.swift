import BlackjackCore
import Foundation

private var checkCount = 0

@MainActor
private func expect(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
  checkCount += 1
  guard try condition() else {
    throw CheckFailure(message: message)
  }
}

private struct CheckFailure: Error, CustomStringConvertible {
  let message: String
  var description: String { message }
}

private func action(
  _ cards: [CardRank],
  _ dealer: CardRank,
  _ rules: TableRules = TableRules()
) throws -> BlackjackAction {
  try BlackjackStrategy.recommend(cards: cards, dealerUpCard: dealer, rules: rules).action
}

do {
  try expect(BlackjackStrategy.evaluate([.ace, .six]) == HandValue(total: 17, isSoft: true, isBlackjack: false), "Soft ace evaluation")
  try expect(BlackjackStrategy.evaluate([.ace, .six, .ten]) == HandValue(total: 17, isSoft: false, isBlackjack: false), "Hard ace evaluation")
  try expect(BlackjackStrategy.evaluate([.ace, .king]).isBlackjack, "Natural blackjack")

  try expect(action([.ten, .six], .six) == .stand, "16 vs 6")
  try expect(action([.ten, .six], .nine) == .surrender, "16 vs 9")
  try expect(action([.ten, .five], .ten) == .surrender, "15 vs 10")
  try expect(action([.ten, .five], .nine) == .hit, "15 vs 9")
  try expect(action([.ten, .two], .four) == .stand, "12 vs 4")
  try expect(action([.ten, .two], .three) == .hit, "12 vs 3")
  try expect(action([.five, .six], .ten) == .double, "11 vs 10")
  try expect(action([.five, .six], .ace) == .hit, "S17 11 vs ace")

  let h17 = TableRules(dealerHitsSoft17: true)
  try expect(action([.five, .six], .ace, h17) == .double, "H17 11 vs ace")
  try expect(action([.ace, .seven], .two, h17) == .double, "H17 soft 18 vs 2")
  try expect(action([.ace, .eight], .six, h17) == .double, "H17 soft 19 vs 6")
  try expect(action([.ten, .seven], .ace, h17) == .surrender, "H17 17 vs ace")
  try expect(action([.ten, .five], .ace, h17) == .surrender, "H17 15 vs ace")
  try expect(action([.eight, .eight], .ace, h17) == .surrender, "H17 8,8 vs ace")

  try expect(action([.ace, .seven], .three) == .double, "Soft 18 vs 3")
  try expect(action([.ace, .seven], .two) == .stand, "Soft 18 vs 2")
  try expect(action([.ace, .seven], .nine) == .hit, "Soft 18 vs 9")
  try expect(action([.ace, .six], .four) == .double, "Soft 17 vs 4")
  try expect(action([.ace, .six], .two) == .hit, "Soft 17 vs 2")
  try expect(action([.ace, .three], .five) == .double, "Soft 14 vs 5")
  try expect(action([.ace, .two, .five], .six) == .stand, "Three-card soft 18 fallback")

  try expect(action([.ace, .ace], .ten) == .split, "Aces split")
  try expect(action([.eight, .eight], .ten) == .split, "Eights split")
  try expect(action([.ten, .ten], .six) == .stand, "Tens stand")
  try expect(action([.nine, .nine], .nine) == .split, "Nines split vs 9")
  try expect(action([.nine, .nine], .seven) == .stand, "Nines stand vs 7")

  let noDAS = TableRules(doubleAfterSplit: false)
  try expect(action([.two, .two], .two, noDAS) == .hit, "No-DAS twos vs 2")
  try expect(action([.two, .two], .four, noDAS) == .split, "No-DAS twos vs 4")
  try expect(action([.six, .six], .two, noDAS) == .hit, "No-DAS sixes vs 2")
  try expect(action([.six, .six], .three, noDAS) == .split, "No-DAS sixes vs 3")

  let noSurrender = TableRules(lateSurrender: false)
  try expect(action([.ten, .six], .ten, noSurrender) == .hit, "No-surrender 16 vs 10")
  try expect(action([.eight, .eight], .ace, noSurrender) == .split, "No-surrender eights vs ace")

  let json = #"{"player_cards":[{"rank":"A","suit":"SPADES","confidence":0.98},{"rank":"7","suit":"HEARTS","confidence":0.96}],"dealer_up_card":{"rank":"9","suit":"DIAMONDS","confidence":0.94},"dealer_visible_cards":[{"rank":"9","suit":"DIAMONDS","confidence":0.94}],"overall_confidence":0.93,"warnings":[]}"#
  let detection = try JSONDecoder().decode(TableDetection.self, from: Data(json.utf8))
  try expect(detection.playerCards.map(\.rank) == [.ace, .seven], "Gemini player-card decoding")
  try expect(detection.dealerUpCard?.rank == .nine, "Gemini dealer-card decoding")
  try expect(detection.isUsable(), "Usable detection confidence")
  try expect(detection.strategySignature() == "7,A|9", "Stable detection signature")

  print("BlackjackCoreChecks: \(checkCount) checks passed")
} catch {
  fputs("BlackjackCoreChecks failed after \(checkCount) checks: \(error)\n", stderr)
  exit(1)
}
