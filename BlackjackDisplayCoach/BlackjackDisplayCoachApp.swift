import MWDATCore
import SwiftUI

@main
struct BlackjackDisplayCoachApp: App {
  @State private var viewModel: CoachViewModel

  init() {
    var configurationError: String?
    do {
      try Wearables.configure()
    } catch {
      configurationError = "Meta DAT configuration failed: \(error.localizedDescription)"
    }

    let model = CoachViewModel(wearables: Wearables.shared)
    model.errorMessage = configurationError
    _viewModel = State(wrappedValue: model)
  }

  var body: some Scene {
    WindowGroup {
      CoachView(viewModel: viewModel)
        .onOpenURL { url in
          Task { await viewModel.handleURL(url) }
        }
    }
  }
}
