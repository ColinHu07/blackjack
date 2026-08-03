import Foundation

public struct RecognitionClient: Sendable {
  private let configuration: APIConfiguration
  private let session: URLSession

  public init(configuration: APIConfiguration, session: URLSession = .shared) {
    self.configuration = configuration
    self.session = session
  }

  public func recognize(jpegData: Data) async throws -> TableDetection {
    guard !jpegData.isEmpty else { throw RecognitionError.emptyImage }
    let endpoint = configuration.baseURL.appending(path: "api/recognize")
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.timeoutInterval = 40
    request.httpBody = jpegData
    request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    if !configuration.sharedToken.isEmpty {
      request.setValue("Bearer \(configuration.sharedToken)", forHTTPHeaderField: "Authorization")
    }

    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else {
      throw RecognitionError.invalidResponse
    }
    guard (200...299).contains(http.statusCode) else {
      let serverError = try? JSONDecoder().decode(ServerError.self, from: data)
      throw RecognitionError.server(
        serverError?.error ?? "Recognition failed with HTTP \(http.statusCode)"
      )
    }
    do {
      return try JSONDecoder().decode(TableDetection.self, from: data)
    } catch {
      throw RecognitionError.invalidPayload(error.localizedDescription)
    }
  }
}

private struct ServerError: Decodable {
  let error: String
}

public enum RecognitionError: LocalizedError {
  case emptyImage
  case invalidResponse
  case server(String)
  case invalidPayload(String)

  public var errorDescription: String? {
    switch self {
    case .emptyImage: "No glasses camera frame is available yet."
    case .invalidResponse: "The recognition server returned an invalid response."
    case .server(let message): message
    case .invalidPayload(let detail): "The card response was invalid: \(detail)"
    }
  }
}
