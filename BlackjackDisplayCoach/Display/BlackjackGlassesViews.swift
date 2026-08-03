import MWDATDisplay

enum BlackjackGlassesViews {
  static func idle(onScan: @escaping @Sendable () -> Void) -> FlexBox {
    FlexBox(direction: .column, spacing: 12) {
      Text("Blackjack Coach", style: .heading)
      Text("Practice / private table", style: .meta, color: .secondary)
      Text("Center your cards and the dealer upcard.", style: .body)
      Button(label: "Scan table", style: .primary, onClick: onScan)
    }
    .padding(24)
    .background(.card)
  }

  static func scanning() -> FlexBox {
    FlexBox(direction: .column, spacing: 12) {
      Text("Scanning…", style: .heading)
      Text("Hold still while two frames are checked.", style: .body)
    }
    .padding(24)
    .background(.card)
  }

  static func result(
    action: String,
    player: String,
    dealer: String,
    hand: String,
    onScan: @escaping @Sendable () -> Void
  ) -> FlexBox {
    FlexBox(direction: .column, spacing: 10) {
      Text(action, style: .heading)
      Text("You \(player) • Dealer \(dealer)", style: .body)
      Text(hand, style: .meta, color: .secondary)
      Button(label: "Scan again", style: .primary, onClick: onScan)
    }
    .padding(24)
    .background(.card)
  }

  static func retry(message: String, onScan: @escaping @Sendable () -> Void) -> FlexBox {
    FlexBox(direction: .column, spacing: 10) {
      Text("Try again", style: .heading)
      Text(String(message.prefix(110)), style: .body)
      Button(label: "Rescan", style: .primary, onClick: onScan)
    }
    .padding(24)
    .background(.card)
  }
}

