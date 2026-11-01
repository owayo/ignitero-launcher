import Foundation
import Observation

@MainActor @Observable
public final class EmbeddedToolsModel {
  public var isLoading = false
  public var errorMessage = ""
  public var usage: AIUsageSnapshot?
  public var isActive = false
  public var onActivityChanged: ((Bool) -> Void)?
  private let service: any EmbeddedToolsServing
  private(set) var request: Task<Void, Never>?
  private var generation = UUID()

  public init(service: any EmbeddedToolsServing = EmbeddedToolsService()) { self.service = service }

  public func openUsage() {
    cancelRequest()
    activate()
    refreshUsage(force: false)
  }
  private func activate() {
    isActive = true
    onActivityChanged?(true)
  }
  public func close() {
    let wasActive = isActive
    cancelRequest()
    isActive = false
    if wasActive { onActivityChanged?(false) }
  }
  public func cancelRequest() {
    generation = UUID()
    request?.cancel()
    request = nil
    isLoading = false
  }
  public func refreshUsage(force: Bool = true) {
    guard isActive else { return }
    cancelRequest()
    let id = generation
    isLoading = true
    errorMessage = ""
    request = Task { [weak self] in
      guard let self else { return }
      do {
        let snapshot = try await service.usage(refresh: force)
        guard generation == id, !Task.isCancelled else { return }
        usage = snapshot
      } catch {
        guard generation == id, !Task.isCancelled else { return }
        errorMessage = error.localizedDescription
      }
      if generation == id {
        isLoading = false
        request = nil
      }
    }
  }
}
