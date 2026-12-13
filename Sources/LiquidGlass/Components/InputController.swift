import SwiftUI

public enum GlassInputChangeReason: String, Sendable {
    case inputChange = "input-change"
    case clearPress = "clear-press"
    case reset, imperative
}

@MainActor public final class GlassInputChange {
    public let reason: GlassInputChangeReason
    public let previousValue: String
    public private(set) var isCancelled = false
    init(reason: GlassInputChangeReason, previousValue: String) {
        self.reason = reason
        self.previousValue = previousValue
    }
    public func cancel() { isCancelled = true }
}

public enum GlassInputIssue: Equatable, Sendable {
    case valueMissing, typeMismatch, tooShort, tooLong, patternMismatch
    case custom(String)
}

public struct GlassInputRules {
    public enum Format: Sendable { case text, email, url }
    public var required: Bool
    public var format: Format
    public var minLength: Int?
    public var maxLength: Int?
    /// A whole-string Swift regular expression. Invalid patterns are ignored.
    public var pattern: String?
    public var validate: ((String) -> String?)?
    public init(
        required: Bool = false, format: Format = .text, minLength: Int? = nil, maxLength: Int? = nil,
        pattern: String? = nil, validate: ((String) -> String?)? = nil
    ) {
        self.required = required
        self.format = format
        self.minLength = minLength
        self.maxLength = maxLength
        self.pattern = pattern
        self.validate = validate
    }
    public func issue(for value: String) -> GlassInputIssue? {
        if value.isEmpty { return required ? .valueMissing : validate?(value).map(GlassInputIssue.custom) }
        switch format {
        case .text: break
        case .url:
            guard let url = URL(string: value, encodingInvalidCharacters: false), url.scheme != nil else {
                return .typeMismatch
            }
        case .email:
            let pieces = value.split(separator: "@", omittingEmptySubsequences: false)
            let ascii = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
            let local = ascii.union(CharacterSet(charactersIn: ".!#$%&'*+/=?^_`{|}~-"))
            let domain = ascii.union(CharacterSet(charactersIn: "-"))
            guard pieces.count == 2, !pieces[0].isEmpty, pieces[0].unicodeScalars.allSatisfy(local.contains),
                !pieces[1].isEmpty,
                pieces[1].split(separator: ".", omittingEmptySubsequences: false).allSatisfy({ label in
                    (1...63).contains(label.utf8.count) && label.first != "-" && label.last != "-"
                        && label.unicodeScalars.allSatisfy(domain.contains)
                })
            else { return .typeMismatch }
        }
        if let minLength, value.utf16.count < minLength { return .tooShort }
        if let maxLength, value.utf16.count > maxLength { return .tooLong }
        if let pattern, let expression = try? Regex(pattern), value.wholeMatch(of: expression) == nil {
            return .patternMismatch
        }
        return validate?(value).map(GlassInputIssue.custom)
    }
}

public typealias GlassInputChangeHandler = @MainActor (String, GlassInputChange) -> Void

/// Only a mounted field owns the attachment. The controller can outlive the
/// view without retaining a parent binding or callbacks from a departed screen.
final class GlassInputAttachment {
    var binding: Binding<String>?
    var onValueChange: GlassInputChangeHandler?
    var rules: GlassInputRules?
    var defaultValue: String?
}

struct GlassInputConnection: DynamicProperty {
    @State var attachment = GlassInputAttachment()
    var binding: Binding<String>?
    var onValueChange: GlassInputChangeHandler?
    var rules: GlassInputRules?
    var defaultValue: String?
    mutating func update() {
        attachment.binding = binding
        attachment.onValueChange = onValueChange
        attachment.rules = rules
        attachment.defaultValue = defaultValue
    }
}

/// A programmatic text field. Use one controller per mounted field.
/// Validation is explicit on the controller and automatic on Return.
@MainActor @Observable public final class GlassInputController {
    private var saved: String
    private let initial: String
    private var changed = false
    private var updating = false
    @ObservationIgnored private var checkedValue: String?
    @ObservationIgnored private weak var attachment: GlassInputAttachment?
    public var onValueChange: GlassInputChangeHandler?
    public var rules: GlassInputRules
    public private(set) var issue: GlassInputIssue?
    public private(set) var attempt = 0
    public var isInvalid: Bool { issue != nil }
    public var filled: Bool { !value.isEmpty }
    private(set) var focusRequest = 0
    public var value: String {
        get { attachment?.binding?.wrappedValue ?? saved }
        set { setValue(newValue) }
    }
    public var binding: Binding<String> {
        Binding(get: { self.value }, set: { self.setValue($0, reason: .inputChange) })
    }
    public init(_ value: String = "", rules: GlassInputRules = .init(), onValueChange: GlassInputChangeHandler? = nil) {
        saved = value
        initial = value
        self.rules = rules
        self.onValueChange = onValueChange
    }
    func attach(_ current: GlassInputAttachment) {
        attachment = current
        if let value = current.binding?.wrappedValue {
            saved = value
        } else if !changed, let start = current.defaultValue {
            saved = start
        }
    }
    func boundValueChanged(_ value: String?) {
        guard let value else { return }
        if saved != value { saved = value }
        if isInvalid && checkedValue != value { setIssue(nil) }
    }
    func detach(_ current: GlassInputAttachment) {
        guard attachment === current else { return }
        if let value = current.binding?.wrappedValue { saved = value }
        attachment = nil
    }
    public func getValue() -> String { value }
    @discardableResult public func setValue(_ next: String, reason: GlassInputChangeReason = .imperative) -> Bool {
        let previous = value
        guard !updating, previous != next else { return false }
        updating = true
        defer { updating = false }
        let change = GlassInputChange(reason: reason, previousValue: previous)
        onValueChange?(next, change)
        if !change.isCancelled { attachment?.onValueChange?(next, change) }
        guard !change.isCancelled else { return false }
        changed = true
        attachment?.binding?.wrappedValue = next
        saved = attachment?.binding?.wrappedValue ?? next
        setIssue(nil)
        return true
    }
    @discardableResult public func clear() -> Bool { setValue("") }
    @discardableResult public func reset() -> Bool {
        let start = attachment?.defaultValue ?? initial
        if start == value {
            setIssue(nil)
            return true
        }
        return setValue(start, reason: .reset)
    }
    public func focus() { focusRequest &+= 1 }

    @discardableResult public func validate() -> Bool {
        setIssue((attachment?.rules ?? rules).issue(for: value))
        return issue == nil
    }
    public func setIssue(_ issue: GlassInputIssue?) {
        checkedValue = issue == nil ? nil : value
        self.issue = issue
        if issue != nil { attempt &+= 1 }
    }
}
@MainActor public func createInputController(_ initial: String = "") -> GlassInputController {
    .init(initial)
}
