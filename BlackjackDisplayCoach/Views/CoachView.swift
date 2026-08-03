import SwiftUI

struct CoachView: View {
  @Bindable var viewModel: CoachViewModel

  private let felt = Color(red: 0.027, green: 0.067, blue: 0.047)
  private let raised = Color(red: 0.063, green: 0.145, blue: 0.102)
  private let accent = Color(red: 0.714, green: 0.961, blue: 0.259)
  private let muted = Color(red: 0.651, green: 0.718, blue: 0.675)

  var body: some View {
    ZStack {
      felt.ignoresSafeArea()
      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          Text("BLACKJACK")
            .font(.caption.bold())
            .foregroundStyle(accent)
          Text("Display Coach")
            .font(.system(size: 40, weight: .black, design: .rounded))
          Text("A cautious camera-to-strategy prototype for practice and consented private tables.")
            .foregroundStyle(muted)

          statusCard
          connectionControls
          rulesCard
          recommendationCard

          Text("The dealer hole card is never inferred. Two glasses-camera frames must agree before a recommendation appears.")
            .font(.footnote)
            .foregroundStyle(muted)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 28)
      }
    }
    .preferredColorScheme(.dark)
    .alert(
      "Needs attention",
      isPresented: Binding(
        get: { viewModel.errorMessage != nil },
        set: { if !$0 { viewModel.dismissError() } }
      )
    ) {
      Button("OK") { viewModel.dismissError() }
      if viewModel.requiresDATAppUpdate {
        Button("Update glasses app") {
          Task { await viewModel.openDATGlassesAppUpdate() }
        }
      }
    } message: {
      Text(viewModel.errorMessage ?? "Unknown error")
    }
  }

  private var statusCard: some View {
    HStack(spacing: 14) {
      Circle()
        .fill(viewModel.isReady ? accent : Color.gray)
        .frame(width: 12, height: 12)
      VStack(alignment: .leading, spacing: 4) {
        Text(viewModel.statusMessage).fontWeight(.semibold)
        Text("Camera \(viewModel.cameraReady ? "ready" : "off") • Display \(viewModel.displayReady ? "ready" : "off")")
          .font(.caption)
          .foregroundStyle(muted)
      }
      Spacer()
      if viewModel.isConnecting || viewModel.isScanning {
        ProgressView().tint(accent)
      }
    }
    .padding(18)
    .background(raised, in: RoundedRectangle(cornerRadius: 20))
  }

  private var connectionControls: some View {
    VStack(alignment: .leading, spacing: 10) {
      sectionLabel("CONNECTION")
      HStack {
        if viewModel.isRegistered {
          Button("Unregister", role: .destructive) {
            Task { await viewModel.unregister() }
          }
        } else {
          Button("Register Meta AI") {
            Task { await viewModel.register() }
          }
          .buttonStyle(.borderedProminent)
          .tint(accent)
          .foregroundStyle(felt)
        }

        if viewModel.isReady {
          Button("Stop") { viewModel.stopCoach() }
            .buttonStyle(.bordered)
        } else {
          Button("Start glasses") {
            Task { await viewModel.startCoach() }
          }
          .buttonStyle(.borderedProminent)
          .disabled(!viewModel.isRegistered || viewModel.isConnecting)
        }
      }
      if viewModel.isRegistered, !viewModel.hasActiveDisplayDevice {
        Text("No connected Display-capable glasses found yet.")
          .font(.caption)
          .foregroundStyle(muted)
      }
    }
  }

  private var rulesCard: some View {
    VStack(alignment: .leading, spacing: 12) {
      sectionLabel("TABLE RULES")
      Text("4–8 deck basic strategy").fontWeight(.semibold)
      Toggle(
        "Dealer hits soft 17 (H17)",
        isOn: Binding(
          get: { viewModel.rules.dealerHitsSoft17 },
          set: viewModel.setDealerHitsSoft17
        )
      )
      Toggle(
        "Double after split (DAS)",
        isOn: Binding(
          get: { viewModel.rules.doubleAfterSplit },
          set: viewModel.setDoubleAfterSplit
        )
      )
      Toggle(
        "Late surrender available",
        isOn: Binding(
          get: { viewModel.rules.lateSurrender },
          set: viewModel.setLateSurrender
        )
      )
    }
    .padding(18)
    .background(raised, in: RoundedRectangle(cornerRadius: 20))
  }

  private var recommendationCard: some View {
    VStack(alignment: .leading, spacing: 9) {
      sectionLabel("BEST PLAY")
      if let play = viewModel.recommendation, let detection = viewModel.detection {
        Text(play.action.rawValue)
          .font(.system(size: 42, weight: .black, design: .rounded))
          .foregroundStyle(accent)
        Text("You \(detection.playerLabel) • Dealer \(detection.dealerUpCard?.rank.rawValue ?? "?")")
          .font(.title3.bold())
        Text(play.handValue.label).foregroundStyle(muted)
        Text(play.reason).font(.subheadline).foregroundStyle(muted)
      } else {
        Text("No hand scanned").font(.title2.bold())
        Text("Center one player hand and the dealer upcard.").foregroundStyle(muted)
      }

      Button(viewModel.isScanning ? "Scanning…" : "Scan table") {
        viewModel.scanTable()
      }
      .buttonStyle(.borderedProminent)
      .tint(accent)
      .foregroundStyle(felt)
      .frame(maxWidth: .infinity)
      .disabled(!viewModel.isReady || viewModel.isScanning)
      .padding(.top, 6)
    }
    .padding(20)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(raised, in: RoundedRectangle(cornerRadius: 24))
  }

  private func sectionLabel(_ text: String) -> some View {
    Text(text)
      .font(.caption2.bold())
      .foregroundStyle(muted)
  }
}

