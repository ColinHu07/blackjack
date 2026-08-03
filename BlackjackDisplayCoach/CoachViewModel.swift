import Foundation
import MWDATCamera
import MWDATCore
import MWDATDisplay
import Observation
import UIKit

@Observable
@MainActor
final class CoachViewModel {
  var registrationState: RegistrationState
  var hasActiveDisplayDevice = false
  var isConnecting = false
  var cameraReady = false
  var displayReady = false
  var isScanning = false
  var statusMessage = "Register with Meta AI"
  var errorMessage: String?
  var detection: TableDetection?
  var recommendation: Recommendation?
  var rules = TableRules()
  var requiresDATAppUpdate = false

  var isRegistered: Bool { registrationState == .registered }
  var isReady: Bool { cameraReady && displayReady }

  @ObservationIgnored private let wearables: WearablesInterface
  @ObservationIgnored private var deviceSelector: AutoDeviceSelector
  @ObservationIgnored private var deviceSession: DeviceSession?
  @ObservationIgnored private var stream: MWDATCamera.Stream?
  @ObservationIgnored private var display: Display?
  @ObservationIgnored private var latestFrame: UIImage?

  @ObservationIgnored private var registrationTask: Task<Void, Never>?
  @ObservationIgnored private var deviceTask: Task<Void, Never>?
  @ObservationIgnored private var sessionStateTask: Task<Void, Never>?
  @ObservationIgnored private var sessionErrorTask: Task<Void, Never>?
  @ObservationIgnored private var scanTask: Task<Void, Never>?

  @ObservationIgnored private var streamStateToken: AnyListenerToken?
  @ObservationIgnored private var frameToken: AnyListenerToken?
  @ObservationIgnored private var streamErrorToken: AnyListenerToken?
  @ObservationIgnored private var displayStateToken: AnyListenerToken?

  init(wearables: WearablesInterface) {
    self.wearables = wearables
    self.registrationState = wearables.registrationState
    self.deviceSelector = AutoDeviceSelector(
      wearables: wearables,
      filter: { $0.supportsDisplay() }
    )
    observeWearables()
  }

  isolated deinit {
    registrationTask?.cancel()
    deviceTask?.cancel()
    sessionStateTask?.cancel()
    sessionErrorTask?.cancel()
    scanTask?.cancel()
    display?.stop()
    stream?.stop()
    deviceSession?.stop()
  }

  func handleURL(_ url: URL) async {
    do {
      _ = try await wearables.handleUrl(url)
    } catch {
      showError("Meta AI callback failed: \(error.localizedDescription)")
    }
  }

  func register() async {
    guard registrationState != .registering else { return }
    do {
      try await wearables.startRegistration()
    } catch {
      showError(error.localizedDescription)
    }
  }

  func unregister() async {
    stopCoach()
    do {
      try await wearables.startUnregistration()
    } catch {
      showError(error.localizedDescription)
    }
  }

  func startCoach() async {
    guard isRegistered else {
      showError("Register the app with Meta AI first.")
      return
    }
    do {
      var permission = try await wearables.checkPermissionStatus(.camera)
      if permission != .granted {
        permission = try await wearables.requestPermission(.camera)
      }
      guard permission == .granted else {
        showError("Glasses camera permission was denied.")
        return
      }
      try startDeviceSession()
    } catch {
      showError("Could not start glasses: \(error.localizedDescription)")
    }
  }

  func stopCoach() {
    scanTask?.cancel()
    scanTask = nil
    display?.stop()
    stream?.stop()
    deviceSession?.stop()
    clearCapabilities()
    deviceSession = nil
    isConnecting = false
    statusMessage = "Session stopped"
  }

  func scanTable() {
    guard !isScanning else { return }
    guard isReady else {
      showError("The camera and glasses display must both be ready.")
      return
    }

    scanTask?.cancel()
    scanTask = Task { [weak self] in
      guard let self else { return }
      isScanning = true
      recommendation = nil
      errorMessage = nil
      statusMessage = "Scanning twice for safety…"
      await showScanningOnDisplay()

      do {
        guard let firstImage = latestFrame?.jpegData(compressionQuality: 0.86) else {
          throw RecognitionError.emptyImage
        }
        try await Task.sleep(for: .milliseconds(700))
        try Task.checkCancellation()
        guard let secondImage = latestFrame?.jpegData(compressionQuality: 0.86) else {
          throw RecognitionError.emptyImage
        }

        let configuration = try APIConfiguration.load()
        let client = RecognitionClient(configuration: configuration)
        async let firstRequest = client.recognize(jpegData: firstImage)
        async let secondRequest = client.recognize(jpegData: secondImage)
        let (first, second) = try await (firstRequest, secondRequest)
        let stable = try stabilize(first, second)
        guard let dealer = stable.dealerUpCard else { throw ScanError.missingDealerCard }
        let play = try BlackjackStrategy.recommend(
          cards: stable.playerCards.map(\.rank),
          dealerUpCard: dealer.rank,
          rules: rules
        )

        detection = stable
        recommendation = play
        isScanning = false
        statusMessage = "Recommendation ready"
        await showResultOnDisplay(stable, play)
      } catch is CancellationError {
        isScanning = false
      } catch {
        isScanning = false
        showError(error.localizedDescription)
        await showRetryOnDisplay(error.localizedDescription)
      }
    }
  }

  func setDealerHitsSoft17(_ enabled: Bool) {
    rules.dealerHitsSoft17 = enabled
    recommendation = nil
  }

  func setDoubleAfterSplit(_ enabled: Bool) {
    rules.doubleAfterSplit = enabled
    recommendation = nil
  }

  func setLateSurrender(_ enabled: Bool) {
    rules.lateSurrender = enabled
    recommendation = nil
  }

  func dismissError() {
    errorMessage = nil
  }

  func openDATGlassesAppUpdate() async {
    do {
      try await wearables.openDATGlassesAppUpdate()
    } catch {
      showError(error.localizedDescription)
    }
  }

  private func observeWearables() {
    registrationTask = Task { [weak self] in
      guard let self else { return }
      for await state in wearables.registrationStateStream() {
        guard !Task.isCancelled else { return }
        registrationState = state
        switch state {
        case .registered:
          statusMessage = isReady ? "Ready to scan" : "Glasses registered"
        case .registering:
          statusMessage = "Registering with Meta AI…"
        case .available, .unavailable:
          stopCoach()
          statusMessage = "Register with Meta AI"
        @unknown default:
          break
        }
      }
    }

    deviceTask = Task { [weak self] in
      guard let self else { return }
      for await device in deviceSelector.activeDeviceStream() {
        guard !Task.isCancelled else { return }
        hasActiveDisplayDevice = device != nil
      }
    }
  }

  private func startDeviceSession() throws {
    guard deviceSession == nil else { return }
    isConnecting = true
    errorMessage = nil
    statusMessage = "Connecting to Display glasses…"

    let session = try wearables.createSession(deviceSelector: deviceSelector)
    deviceSession = session
    let stateStream = session.stateStream()
    let errorStream = session.errorStream()

    sessionStateTask = Task { [weak self] in
      for await state in stateStream {
        guard let self, !Task.isCancelled else { return }
        switch state {
        case .started:
          await setupCapabilities(on: session)
        case .paused:
          statusMessage = "Glasses session paused"
        case .stopped:
          clearCapabilities()
          deviceSession = nil
          isConnecting = false
          statusMessage = "Session stopped"
          return
        case .idle, .starting, .stopping:
          break
        @unknown default:
          break
        }
      }
    }

    sessionErrorTask = Task { [weak self] in
      for await error in errorStream {
        guard let self, !Task.isCancelled else { return }
        requiresDATAppUpdate = error == .datAppOnTheGlassesUpdateRequired
        showError(error.localizedDescription)
      }
    }
    try session.start()
  }

  private func setupCapabilities(on session: DeviceSession) async {
    if stream == nil { setupCamera(on: session) }
    if display == nil { setupDisplay(on: session) }
  }

  private func setupCamera(on session: DeviceSession) {
    let configuration = StreamConfiguration(
      videoCodec: .raw,
      resolution: .medium,
      frameRate: 2
    )
    do {
      guard let capability = try session.addStream(config: configuration) else {
        showError("The glasses camera stream could not be created.")
        return
      }
      stream = capability
      streamStateToken = capability.statePublisher.listen { [weak self] state in
        Task { @MainActor [weak self] in self?.handleStreamState(state) }
      }
      frameToken = capability.videoFramePublisher.listen { [weak self] frame in
        guard let image = frame.makeUIImage() else { return }
        Task { @MainActor [weak self] in self?.latestFrame = image }
      }
      streamErrorToken = capability.errorPublisher.listen { [weak self] error in
        Task { @MainActor [weak self] in self?.showError(error.localizedDescription) }
      }
      capability.start()
    } catch {
      showError("Camera stream failed: \(error.localizedDescription)")
    }
  }

  private func setupDisplay(on session: DeviceSession) {
    do {
      let capability = try session.addDisplay()
      display = capability
      displayStateToken = capability.statePublisher.listen { [weak self] state in
        Task { @MainActor [weak self] in await self?.handleDisplayState(state) }
      }
      capability.start()
    } catch {
      showError("Display attach failed: \(error.localizedDescription)")
    }
  }

  private func handleStreamState(_ state: StreamState) {
    switch state {
    case .streaming:
      cameraReady = true
      updateReadyState()
    case .stopped:
      cameraReady = false
      latestFrame = nil
    case .waitingForDevice, .starting, .stopping, .paused:
      cameraReady = false
    }
  }

  private func handleDisplayState(_ state: DisplayState) async {
    switch state {
    case .started:
      displayReady = true
      updateReadyState()
      await showIdleOnDisplay()
    case .stopping, .stopped:
      displayReady = false
    case .starting:
      break
    }
  }

  private func updateReadyState() {
    isConnecting = !isReady
    if isReady { statusMessage = "Ready to scan" }
  }

  private func stabilize(_ first: TableDetection, _ second: TableDetection) throws -> TableDetection {
    guard first.isUsable(), second.isUsable() else {
      let warning = Array(Set(first.warnings + second.warnings)).joined(separator: " ")
      throw ScanError.lowConfidence(warning)
    }
    guard first.strategySignature() == second.strategySignature() else {
      throw ScanError.disagreement
    }
    return second.overallConfidence >= first.overallConfidence ? second : first
  }

  private func showIdleOnDisplay() async {
    await sendToDisplay(
      BlackjackGlassesViews.idle { [weak self] in
        Task { @MainActor [weak self] in self?.scanTable() }
      }
    )
  }

  private func showScanningOnDisplay() async {
    await sendToDisplay(BlackjackGlassesViews.scanning())
  }

  private func showResultOnDisplay(_ detection: TableDetection, _ play: Recommendation) async {
    await sendToDisplay(
      BlackjackGlassesViews.result(
        action: play.action.rawValue,
        player: detection.playerLabel,
        dealer: detection.dealerUpCard?.rank.rawValue ?? "?",
        hand: play.handValue.label,
        onScan: { [weak self] in
          Task { @MainActor [weak self] in self?.scanTable() }
        }
      )
    )
  }

  private func showRetryOnDisplay(_ message: String) async {
    await sendToDisplay(
      BlackjackGlassesViews.retry(message: message) { [weak self] in
        Task { @MainActor [weak self] in self?.scanTable() }
      }
    )
  }

  private func sendToDisplay<View: DisplayableView>(_ view: View) async {
    guard let display, displayReady else { return }
    do {
      try await display.send(view)
    } catch {
      showError("Could not update the glasses display: \(error.localizedDescription)")
    }
  }

  private func clearCapabilities() {
    streamStateToken = nil
    frameToken = nil
    streamErrorToken = nil
    displayStateToken = nil
    stream = nil
    display = nil
    latestFrame = nil
    cameraReady = false
    displayReady = false
    isScanning = false
  }

  private func showError(_ message: String) {
    errorMessage = message
    isConnecting = false
    statusMessage = "Needs attention"
  }
}

private enum ScanError: LocalizedError {
  case lowConfidence(String)
  case disagreement
  case missingDealerCard

  var errorDescription: String? {
    switch self {
    case .lowConfidence(let warning):
      warning.isEmpty ? "Cards were not clear enough. Hold still and try again." : warning
    case .disagreement:
      "Two scans disagreed. Keep your hand and the dealer upcard centered, then retry."
    case .missingDealerCard:
      "The dealer upcard was not visible."
    }
  }
}

