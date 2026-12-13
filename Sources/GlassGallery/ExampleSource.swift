import SwiftUI
import LiquidGlass

/// The same Swift files are compiled against the library during verification.
/// The gallery reads them as plain text. It never evaluates the bundled examples.
struct ExampleSource: Identifiable, Sendable {
    let id: String
    let type: String
    let code: String

    static let all: [Self] = {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        guard let directory = bundle.url(forResource: "Recipes", withExtension: nil),
            let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        else { return [] }
        return files.sorted { $0.lastPathComponent < $1.lastPathComponent }.flatMap { file -> [Self] in
            guard file.pathExtension == "swift", let raw = try? String(contentsOf: file, encoding: .utf8) else {
                return []
            }
            let entries = raw.components(separatedBy: "// MARK: - ")
            let imports = (entries.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return entries.dropFirst().compactMap { entry in
                let parts = entry.split(separator: "\n", maxSplits: 1)
                guard parts.count == 2 else { return nil }
                let body = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                guard let line = body.split(separator: "\n").first(where: { $0.hasPrefix("struct ") }),
                    let name = line.dropFirst(7).split(separator: ":").first
                else { return nil }
                return Self(id: String(parts[0]), type: String(name), code: imports + "\n\n" + body + "\n")
            }
        }
    }()

    /// Color the display copy. Sharing, selecting and copying preserve the complete source text.
    func highlighted(dark: Bool) -> AttributedString {
        let pattern =
            #"//[^\n]*|"(?:[^"\\]|\\.)*"|@\w+|\b(?:import|struct|private|let|var|in|some|if|else|return|try|await|throw|func|static|true|false|nil)\b|\b[A-Z]\w*|\b\d+(?:\.\d+)?\b"#
        guard let parser = try? NSRegularExpression(pattern: pattern) else { return AttributedString(code) }
        var output = AttributedString()
        var cursor = code.startIndex
        let bounds = NSRange(code.startIndex..<code.endIndex, in: code)
        for match in parser.matches(in: code, range: bounds) {
            guard let range = Range(match.range, in: code) else { continue }
            output.append(AttributedString(code[cursor..<range.lowerBound]))
            let word = code[range]
            let color: UInt32
            if word.hasPrefix("//") {
                color = dark ? 0x9ba7b3 : 0x596575
            } else if word.hasPrefix("\"") {
                color = dark ? 0xffaaa0 : 0xa5272b
            } else if word.first?.isUppercase == true {
                color = dark ? 0x80d6cc : 0x00685e
            } else if word.first?.isNumber == true {
                color = dark ? 0x9fc3ff : 0x2043ae
            } else {
                color = dark ? 0xe8a1fa : 0x923092
            }
            var part = AttributedString(word)
            part[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self] = Color(glassHex: color)
            output.append(part)
            cursor = range.upperBound
        }
        output.append(AttributedString(code[cursor...]))
        return output
    }
}

struct ExampleSheet: View {
    let example: ExampleSource
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var copied = false
    @State private var wrap = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Text("\(example.type).swift")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Toggle("Wrap lines", isOn: $wrap)
                        .toggleStyle(.button)
                        .font(.callout)
                        .help("Wrap lines")
                }
                .padding(.horizontal, 18).padding(.vertical, 10)
                Divider()
                ScrollView(wrap ? .vertical : [.horizontal, .vertical]) {
                    Text(example.highlighted(dark: scheme == .dark))
                        .font(.system(.callout, design: .monospaced))
                        .lineSpacing(4)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: !wrap, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Color.secondary.opacity(0.055))
                Divider()
                HStack(spacing: 16) {
                    ShareLink(item: example.code) {
                        Label("Share Swift", systemImage: "square.and.arrow.up")
                    }
                    .labelStyle(.iconOnly).help("Share Swift")
                    Spacer()
                    Button {
                        #if os(macOS)
                        NSPasteboard.general.clearContents()
                        copied = NSPasteboard.general.setString(example.code, forType: .string)
                        #else
                        UIPasteboard.general.string = example.code
                        copied = true
                        #endif
                    } label: {
                        Label(copied ? "Copied" : "Copy Swift", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(.borderedProminent)
                    .task(id: copied) {
                        guard copied else { return }
                        do { try await Task.sleep(for: .seconds(2)) } catch { return }
                        copied = false
                    }
                }
                .padding(.horizontal, 18).padding(.vertical, 12)
            }
            .navigationTitle("Swift example")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 500, idealWidth: 760, minHeight: 420, idealHeight: 600)
        #endif
    }
}
