import Foundation

public struct APIConfiguration: Sendable {
  public let baseURL: URL
  public let sharedToken: String

  public init(baseURL: URL, sharedToken: String) {
    self.baseURL = baseURL
    self.sharedToken = sharedToken
  }

  public static func load(bundle: Bundle = .main) throws -> APIConfiguration {
    guard
      let rawURL = bundle.object(forInfoDictionaryKey: "BlackjackAPIURL") as? String,
      !rawURL.isEmpty,
      !rawURL.contains("$("),
      let baseURL = URL(string: rawURL)
    else {
      throw APIConfigurationError.missingURL
    }
    let token = bundle.object(forInfoDictionaryKey: "BlackjackAPIToken") as? String ?? ""
    return APIConfiguration(baseURL: baseURL, sharedToken: token)
  }
}

public enum APIConfigurationError: LocalizedError {
  case missingURL

  public var errorDescription: String? {
    "Set BLACKJACK_API_URL in the app target's Build Settings before scanning."
  }
}

