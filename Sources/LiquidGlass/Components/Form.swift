import SwiftUI

/// One successful control in a native form. Duplicate names retain view order.
public struct GlassFormField: Equatable, Sendable {
    public let name: String
    public let value: String
    public let form: String?
    public init(name: String, value: String, form: String? = nil) {
        self.name = name
        self.value = value
        self.form = form
    }
}

public struct GlassFormValues: Equatable, Sendable {
    public let fields: [GlassFormField]
    public init(_ fields: [GlassFormField] = []) { self.fields = fields }
    public subscript(_ name: String) -> String? { fields.first { $0.name == name }?.value }
    public func values(for name: String) -> [String] { fields.filter { $0.name == name }.map(\.value) }
    public var queryItems: [URLQueryItem] { fields.map { URLQueryItem(name: $0.name, value: $0.value) } }
}

private enum FormEntries: PreferenceKey {
    static let defaultValue: [GlassFormField] = []
    static func reduce(value: inout [GlassFormField], nextValue: () -> [GlassFormField]) { value += nextValue() }
}
private enum FormOwner: EnvironmentKey { static let defaultValue: String? = nil }
private extension EnvironmentValues {
    var formOwner: String? {
        get { self[FormOwner.self] }
        set { self[FormOwner.self] = newValue }
    }
}
private struct FormEntry: ViewModifier {
    var name: String?
    var value: String?
    var owner: String?
    @Environment(\.formOwner) var inherited
    @Environment(\.isEnabled) var enabled
    @ViewBuilder func body(content: Content) -> some View {
        if let name, !name.isEmpty {
            content.preference(
                key: FormEntries.self,
                value: enabled ? value.map { [.init(name: name, value: $0, form: owner ?? inherited)] } ?? [] : [])
        } else {
            content
        }
    }
}

public extension View {
    /// Supply a custom field, or serialize a model with a custom string representation.
    /// Disabled fields and nil values are omitted. Empty strings are retained.
    func glassFormField(_ name: String?, value: String?, form: String? = nil) -> some View {
        modifier(FormEntry(name: name, value: value, owner: form))
    }
    /// Group controls without changing their layout. A field with an explicit
    /// owner can be placed outside the form under the same observing ancestor.
    func glassForm(_ name: String) -> some View { environment(\.formOwner, name) }
    /// Collect named controls under this view. No data is persisted or submitted.
    func glassFormValues(_ output: Binding<GlassFormValues>, for form: String? = nil) -> some View {
        onPreferenceChange(FormEntries.self) { entries in
            let next = GlassFormValues(entries.filter { form == nil || $0.form == form })
            if output.wrappedValue != next { output.wrappedValue = next }
        }
    }
}
