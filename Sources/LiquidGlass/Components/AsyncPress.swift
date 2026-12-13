import SwiftUI

/// State shared by a native button and its label. Call cancel() to discard an
/// outstanding result. A late completion can never win over a newer press.
@MainActor @Observable public final class GlassButtonActivity {
    public private(set) var pending: UUID?
    public var isPending: Bool { pending != nil }
    public private(set) var error: (any Error)?
    private(set) var failedButton: UUID?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var voice: Task<Void, Never>?
    @ObservationIgnored private var generation = UUID()

    public init() {}
    public func cancel() {
        generation = UUID()
        work?.cancel()
        work = nil
        voice?.cancel()
        voice = nil
        pending = nil
        error = nil
        failedButton = nil
    }
    func run(
        id: UUID, announcement: String,
        operation: @escaping @MainActor () async throws -> Void,
        onError: @escaping @MainActor (any Error) -> Void,
        success: @escaping @MainActor () -> Void
    ) {
        guard !isPending else { return }
        let stamp = UUID()
        generation = stamp
        pending = id
        error = nil
        failedButton = nil
        if !announcement.isEmpty {
            voice = Task {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                if !Task.isCancelled { AccessibilityNotification.Announcement(announcement).post() }
            }
        }
        work = Task { [weak self] in
            let failure: (any Error)?
            do {
                try Task.checkCancellation()
                try await operation()
                failure = nil
            } catch { failure = error }
            guard let self, self.generation == stamp, !Task.isCancelled else { return }
            self.voice?.cancel()
            self.voice = nil
            self.work = nil
            self.pending = nil
            if let failure {
                self.error = failure
                self.failedButton = id
                onError(failure)
            } else {
                success()
            }
        }
    }
}

private enum PressPending: EnvironmentKey { static let defaultValue = false }
public extension EnvironmentValues {
    /// A label can replace its icon or words while its native action runs.
    var isGlassButtonPending: Bool {
        get { self[PressPending.self] }
        set { self[PressPending.self] = newValue }
    }
}

struct GlassPressOperation {
    let announcement: String
    let activity: GlassButtonActivity?
    let perform: @MainActor () async throws -> Void
    let onError: @MainActor (any Error) -> Void
}

@MainActor struct GlassPressButton<Label: View>: View {
    let operation: GlassPressOperation
    let role: ButtonRole?
    @ViewBuilder let label: () -> Label
    @State private var own = GlassButtonActivity()
    @State private var id = UUID()

    var body: some View {
        let state = operation.activity ?? own
        let pending = state.pending == id
        let error = state.failedButton == id ? state.error?.localizedDescription : nil
        Button(role: role) {
            state.run(
                id: id, announcement: operation.announcement, operation: operation.perform, onError: operation.onError,
                success: {})
        } label: {
            label().environment(\.isGlassButtonPending, pending)
        }
        .disabled(state.isPending)
        .accessibilityValue(error ?? (pending ? operation.announcement : ""))
        .onDisappear { if state.pending == id { state.cancel() } }
    }
}
