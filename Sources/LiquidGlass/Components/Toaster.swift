import SwiftUI

public enum GlassToastType: String, Sendable { case `default`, success, info, warning, error, loading }
public enum GlassToastDismissReason: Sendable { case timeout, closePress, swipe, escapeKey, action, imperative }
public enum GlassToastPriority: Sendable { case polite, assertive }
public struct GlassToastAction {
    public var label: String
    public var href: URL?
    public var dismiss: Bool
    public var perform: @MainActor () async throws -> Void
    public init(
        _ label: String, href: URL? = nil, dismiss: Bool = true,
        perform: @escaping @MainActor () async throws -> Void = {}
    ) {
        self.label = label
        self.href = href
        self.dismiss = dismiss
        self.perform = perform
    }
}
public typealias GlassToastCancel = GlassToastAction
public struct GlassToastData: Identifiable, ExpressibleByStringLiteral {
    public var id: String
    public var title: String
    public var description: String?
    public var type: GlassToastType
    /// Seconds. Nil uses the toaster default (loading toasts wait indefinitely).
    public var duration: TimeInterval?
    public var priority: GlassToastPriority?
    public var action, cancel: GlassToastAction?
    public var dismissible: Bool
    public var icon: AnyView?
    public var data: Any?
    public var onDismiss: ((GlassToastDismissReason) -> Void)?
    public var shouldDismiss: ((GlassToastDismissReason) -> Bool)?
    public internal(set) var version = 0
    public init(
        _ title: String, id: String = UUID().uuidString, description: String? = nil, type: GlassToastType = .default,
        duration: TimeInterval? = nil, priority: GlassToastPriority? = nil, action: GlassToastAction? = nil,
        cancel: GlassToastCancel? = nil,
        dismissible: Bool = true, icon: AnyView? = nil, data: Any? = nil,
        shouldDismiss: ((GlassToastDismissReason) -> Bool)? = nil, onDismiss: ((GlassToastDismissReason) -> Void)? = nil
    ) {
        self.title = title
        self.id = id
        self.description = description
        self.type = type
        self.duration = duration
        self.priority = priority
        self.action = action
        self.cancel = cancel
        self.dismissible = dismissible
        self.icon = icon
        self.data = data
        self.onDismiss = onDismiss
        self.shouldDismiss = shouldDismiss
    }
    public init(stringLiteral value: String) { self.init(value) }
    public var announcementPriority: GlassToastPriority { priority ?? (type == .error ? .assertive : .polite) }
}

@MainActor @Observable public final class GlassToastCenter {
    public var duration: TimeInterval
    public private(set) var toasts: [GlassToastData] = []
    public private(set) var pending = Set<String>()
    public private(set) var paused = false
    @ObservationIgnored private var remaining = [String: TimeInterval]()
    @ObservationIgnored private var tasks = [String: Task<Void, Never>]()
    @ObservationIgnored private var serial = 0
    @ObservationIgnored private var subscribers = [UUID: () -> Void]()
    public init(duration: TimeInterval = 5) { self.duration = duration }
    @discardableResult public func subscribe(_ handler: @escaping () -> Void) -> () -> Void {
        let id = UUID()
        subscribers[id] = handler
        return { [weak self] in self?.subscribers[id] = nil }
    }
    public func pause() { paused = true }
    public func resume() { paused = false }
    private func changed() { for subscriber in Array(subscribers.values) { subscriber() } }
    private func prepare(_ input: GlassToastData) -> GlassToastData {
        var data = input
        serial += 1
        data.version = serial
        remaining[data.id] = data.duration ?? (data.type == .loading ? .infinity : duration)
        return data
    }
    @discardableResult public func callAsFunction(_ data: GlassToastData) -> String {
        if !update(data.id, data) {
            let first = prepare(data)
            toasts.insert(first, at: 0)
            changed()
        }
        return data.id
    }
    @discardableResult public func callAsFunction(
        _ title: String, id: String = UUID().uuidString, description: String? = nil,
        type: GlassToastType = .default, duration: TimeInterval? = nil, action: GlassToastAction? = nil,
        cancel: GlassToastAction? = nil, dismissible: Bool = true
    ) -> String {
        self(
            .init(
                title, id: id, description: description, type: type, duration: duration, action: action, cancel: cancel,
                dismissible: dismissible))
    }
    @discardableResult private func send(_ input: GlassToastData, _ type: GlassToastType) -> String {
        var item = input
        item.type = type
        return self(item)
    }
    @discardableResult public func success(_ item: GlassToastData) -> String { send(item, .success) }
    @discardableResult public func info(_ item: GlassToastData) -> String { send(item, .info) }
    @discardableResult public func warning(_ item: GlassToastData) -> String { send(item, .warning) }
    @discardableResult public func error(_ item: GlassToastData) -> String { send(item, .error) }
    @discardableResult public func loading(_ item: GlassToastData) -> String { send(item, .loading) }
    @discardableResult public func update(_ id: String, _ data: GlassToastData) -> Bool {
        guard let index = toasts.firstIndex(where: { $0.id == id }) else { return false }
        var data = data
        data.id = id
        let next = prepare(data)
        toasts[index] = next
        changed()
        return true
    }
    @discardableResult public func update(_ id: String, change: (inout GlassToastData) -> Void) -> Bool {
        guard var item = toasts.first(where: { $0.id == id }) else { return false }
        change(&item)
        return update(id, item)
    }
    public func dismiss(_ id: String? = nil) {
        for t in toasts where id == nil || id == t.id { close(t.id, reason: .imperative) }
    }
    @discardableResult public func close(_ id: String, reason: GlassToastDismissReason) -> Bool {
        guard let entry = toasts.first(where: { $0.id == id }) else { return false }
        if [.closePress, .swipe, .escapeKey].contains(reason) && !entry.dismissible { return false }
        guard entry.shouldDismiss?(reason) != false else { return false }
        toasts.removeAll { $0.id == id }
        remaining[id] = nil
        pending.remove(id)
        tasks.removeValue(forKey: id)?.cancel()
        entry.onDismiss?(reason)
        changed()
        return true
    }
    func advance(_ seconds: Double, visible: [String]) {
        guard !paused, seconds > 0 else { return }
        for id in visible where !pending.contains(id) {
            guard let time = remaining[id], time.isFinite else { continue }
            if time <= seconds {
                remaining[id] = nil
                close(id, reason: .timeout)
            } else {
                remaining[id] = time - seconds
            }
        }
    }
    func perform(_ command: GlassToastAction, for id: String, cancel: Bool = false) {
        guard !pending.contains(id), let version = toasts.first(where: { $0.id == id })?.version else { return }
        pending.insert(id)
        tasks[id] = Task { @MainActor [weak self] in
            var success = true
            do { try await command.perform() } catch { success = false }
            guard !Task.isCancelled, let self else { return }
            self.pending.remove(id)
            self.tasks[id] = nil
            if success && command.dismiss && self.toasts.contains(where: { $0.id == id && $0.version == version }) {
                self.close(id, reason: cancel ? .closePress : .action)
            }
        }
    }
    /// Replace a loading toast only if it has not been closed or superseded.
    @discardableResult public func promise<Value>(
        loading: GlassToastData,
        success: ((Value) -> GlassToastData)? = nil, error: ((Error) -> GlassToastData)? = nil,
        operation: @escaping @MainActor () async throws -> Value
    ) -> String {
        let id = self.loading(loading)
        let version = toasts.first(where: { $0.id == id })?.version
        Task { @MainActor [weak self] in
            var result: GlassToastData?
            do {
                let value = try await operation()
                result = success?(value)
                if result?.type == .default { result?.type = .success }
            } catch let failure {
                result = error?(failure)
                if result?.type == .default { result?.type = .error }
            }
            guard let self, let version, self.toasts.contains(where: { $0.id == id && $0.version == version }) else {
                return
            }
            if let result { self.update(id, result) } else { self.dismiss(id) }
        }
        return id
    }
}
@MainActor public let toast = GlassToastCenter()
@MainActor public func createToaster(duration: TimeInterval = 5) -> GlassToastCenter { .init(duration: duration) }
