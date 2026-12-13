import SwiftUI
import LiquidGlass

struct PopupExamples: View {
    let family: String, variant: String, size: CGSize, center: GlassToastCenter
    @State private var open = false
    @Environment(\.colorScheme) private var scheme
    @State private var choice: String?
    @State private var sidebar = true
    @State private var preview = false
    @State private var sort = "name"
    @State private var board = "Spring launch"
    @State private var edit = ""
    @State private var empty = false
    @State private var suppress = false
    @State private var asking = true
    @State private var outcome = "Close Draft"
    @State private var copied = false
    @State private var confirm = GlassDialogController()
    @FocusState private var editing: Bool
    var body: some View {
        switch family {
        case "dialog": dialogs
        case "select":
            GlassSelect(
                "Delivery",
                options: [
                    .init("standard", "Standard"), .init("express", "Express"), .init("same-day", "Same day"),
                    .init("pickup", "Pickup (closed today)", disabled: true),
                ], value: $choice, placeholder: "Choose a speed")
        case "menu": menus
        case "dropdown-menu":
            if variant == "group" {
                MessageGroup(width: size.width, center: center, dropdown: true)
            } else {
                GlassDropdownMenu(
                    items: [
                        option("Rename", "pencil"), option("Duplicate", "square.on.square"),
                        option("Share", "square.and.arrow.up"), .separator, remove,
                    ],
                    over: variant == "stretch" ? nil : .center
                ) { binding in
                    GlassButton(size: .lg, action: { binding.wrappedValue.toggle() }) {
                        HStack(spacing: 8) {
                            GlassPopupText(variant == "stretch" ? "Actions" : "Options", buttonSize: .lg)
                            GlassIcon("chevron.down", size: 16, strokeWidth: 1.5).opacity(0.6)
                        }
                    }
                }
            }
        default: popover
        }
    }
    private func option(_ title: String, _ image: String? = nil, shortcut: String? = nil) -> GlassMenuItem {
        .action(title, systemImage: image, shortcut: shortcut) { center.info(.init(title)) }
    }
    private var remove: GlassMenuItem {
        .action("Delete", systemImage: "trash", destructive: true) { center.info("Deleted") }
    }
    private var library: [GlassMenuItem] {
        [
            option("Save to library", "heart"), option("Share", "square.and.arrow.up"),
            option("Download", "arrow.down.to.line"),
            .submenu(
                "Move to", systemImage: "folder.badge.plus",
                items: [option("Favourites"), option("Archive"), option("New folder…")]),
            .separator, remove,
        ]
    }
    @ViewBuilder private var menus: some View {
        switch variant {
        case "commands": CommandMenuDemo()
        case "options":
            GlassMenu(
                items: [
                    .group(
                        "Show",
                        items: [.checkbox("Sidebar", checked: $sidebar), .checkbox("Preview", checked: $preview)]),
                    .separator,
                    .group(
                        "Sort by",
                        items: [
                            .radio("Name", value: "name", selection: $sort),
                            .radio("Date modified", value: "date", selection: $sort),
                            .radio("Size", value: "size", selection: $sort),
                        ]),
                    .separator, option("Refresh", shortcut: "⌘R"),
                ], width: 224, align: .center
            ) { binding in
                Button {
                    binding.wrappedValue.toggle()
                } label: {
                    HStack(spacing: 8) {
                        GlassIcon("slider.horizontal.3", size: 16, strokeWidth: 1.5)
                        GlassText("View", size: 15, weight: .medium, lineHeight: 22.5)
                    }.padding(.horizontal, 21).frame(height: 48)
                }.buttonStyle(GlassButtonStyle(size: .lg, padding: false))
            }
        case "sides":
            VStack(spacing: 8) {
                sideButton(.top, "up")
                HStack(spacing: 64) {
                    sideButton(.left, "left")
                    sideButton(.right, "right")
                }
                sideButton(.bottom, "down")
            }
        default:
            GlassMenu(items: library, align: .center) { binding in
                GlassButton("", systemImage: "ellipsis", size: .lg) { binding.wrappedValue.toggle() }
                    .accessibilityLabel("More")
            }
        }
    }
    private func sideButton(_ side: GlassPopupSide, _ icon: String) -> some View {
        GlassMenu(
            items: [option("Rename"), option("Duplicate"), option("Archive")],
            width: 176, side: side, align: .center
        ) { binding in
            GlassButton("", systemImage: "arrow." + icon, size: .lg) { binding.wrappedValue.toggle() }
                .accessibilityLabel(icon.capitalized)
        }
    }
    private var popover: some View {
        let reminders = ["In an hour", "Tonight at 8", "Tomorrow morning"]
        return GlassPopover(isPresented: $open) {
            GlassPopoverTrigger(choice ?? "Remind me", systemImage: "alarm", isPresented: $open)
        } content: {
            GlassPopoverTitle("Remind me")
            GlassPopoverDescription("We will send one notification, then leave you alone.")
            VStack(spacing: 6) {
                ForEach(reminders.indices, id: \.self) { i in
                    GlassPopoverClose(alignment: .leading, horizontalPadding: 20, action: { choice = reminders[i] }) {
                        HStack(spacing: 8) {
                            GlassIcon(["alarm", "moon.illustration", "sunrise"][i], size: 16, strokeWidth: 1.5)
                            GlassText(reminders[i], size: 14, weight: .semibold, lineHeight: 20, alignment: .leading)
                        }
                    }
                }
            }
        }
    }
    @ViewBuilder private var dialogs: some View {
        switch variant {
        case "async": AsyncDialogExample()
        case "alert":
            GlassDialog(controller: confirm, alert: true) {
                GlassButton(
                    empty ? "Put them back" : "Empty Trash", systemImage: empty ? "arrow.counterclockwise" : "trash",
                    iconPosition: .start, size: .lg
                ) {
                    if empty {
                        empty = false
                    } else if !asking {
                        empty = true
                    } else {
                        Task {
                            if await confirm.confirm() {
                                empty = true
                                asking = !suppress
                            }
                        }
                    }
                }
            } content: {
                GlassDialogIcon { GlassIcon("trash", size: 32, strokeWidth: 1.5) }
                GlassDialogTitle("Empty the trash?")
                GlassDialogDescription("Three boards will be deleted for good. You can’t undo this.")
                GlassCheckbox(checked: $suppress, label: "Don’t ask again", size: .sm).padding(.top, 4)
                GlassDialogFooter {
                    GlassDialogClose("Cancel")
                    GlassDialogClose("Empty Trash", variant: .solid)
                }
            }
        case "stack":
            GlassDialog(isPresented: $open, alert: true) {
                GlassButton(
                    outcome, systemImage: outcome == "Close Draft" ? "xmark" : "square.and.pencil",
                    iconPosition: .start, size: .lg
                ) {
                    if outcome == "Close Draft" { open = true } else { outcome = "Close Draft" }
                }
            } content: {
                GlassDialogTitle("Save the changes to “Spring launch”?")
                GlassDialogDescription("If you don’t, they will be lost.")
                GlassDialogFooter {
                    GlassDialogClose("Cancel")
                    GlassDialogClose("Don’t Save", variant: .destructive) { outcome = "Closed without saving" }
                    GlassDialogClose("Save", variant: .solid) { outcome = "Saved and closed" }
                }
            }
        case "inline": album
        default:
            GlassDialog(isPresented: $open) {
                GlassButton(board, systemImage: "pencil", iconPosition: .start, size: .lg) {
                    edit = board
                    open = true
                }
            } content: {
                GlassDialogTitle("Rename Board")
                GlassDialogDescription("Everyone on the team will see the new name.")
                TextField("Board name", text: $edit).textFieldStyle(.plain).padding(.horizontal, 20).frame(height: 48)
                    .background(.primary.opacity(0.08), in: Capsule()).padding(.horizontal, -8)
                    .focused($editing).onSubmit(save).onAppear { editing = true }
                GlassDialogFooter {
                    GlassDialogClose("Cancel")
                    Button("Save", action: save).buttonStyle(.glassDialog(.solid)).disabled(
                        edit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
    private func save() {
        let text = edit.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            board = text
            open = false
        }
    }
    private var album: some View {
        let w = min(576, max(260, size.width))
        let h = min(size.height - 20, 416)
        return GlassDialog(isPresented: $open, inline: true) {
            VStack {
                Spacer()
                GlassButton(
                    copied ? "Link copied" : "Share album", systemImage: "link", iconPosition: .start, size: .lg
                ) { open = true }
            }.padding(.bottom, 32).frame(width: w, height: h)
        } content: {
            GlassDialogTitle("Share This Album")
            GlassDialogDescription("Anyone with the link can see all 8 photos. You can turn it off at any time.")
            GlassDialogFooter {
                GlassDialogClose("Not Now")
                GlassDialogClose("Copy Link", variant: .solid) {
                    let url = "https://example.com/albums/lisbon"
                    #if os(macOS)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(url, forType: .string)
                    #else
                    UIPasteboard.general.string = url
                    #endif
                    copied = true
                }
            }
        }.glassBackdrop {
            VStack(spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    GlassText("Lisbon, May", size: 18, weight: .semibold, lineHeight: 28, tracking: -0.45)
                    Spacer()
                    GlassText("8 photos", size: 14, lineHeight: 20).opacity(0.6)
                }.padding(.horizontal, 4).frame(height: 28)
                let count = 2
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 8 / count), spacing: 12)
                {
                    ForEach(0..<8) { i in
                        RoundedRectangle(cornerRadius: 16).fill(Palette.rainbow[i]).frame(
                            height: (h - 84 - Double(count - 1) * 12) / Double(count))
                    }
                }
            }.padding(20).background(scheme == .dark ? Palette.carbon : Color.white).foregroundStyle(
                scheme == .dark ? Color.white : Palette.carbon)
        }.clipShape(RoundedRectangle(cornerRadius: 28))
    }
}

/// A local, repeatable example of asynchronous selection and native adaptation.
private struct CommandMenuDemo: View {
    @State private var status = "Ready to sync"
    @State private var sheet = false
    @State private var pinned = false
    @State private var popup = createMenuController()
    var body: some View {
        VStack(spacing: 28) {
            GlassTabs(
                options: [.init(false, "Popover"), .init(true, "Sheet")], value: $sheet, label: "Presentation",
                size: .sm)
            GlassMenu(
                "Draft actions", systemImage: "chevron.down",
                items: [
                    .asyncAction("Sync draft", systemImage: "arrow.triangle.2.circlepath", shortcut: "Mod+Shift+S") {
                        status = "Syncing…"
                        try await Task.sleep(for: .seconds(1.25))
                        status = "Draft synced"
                    },
                    .checkbox(pinned ? "Unpin draft" : "Pin draft", checked: $pinned, value: "pin"),
                    .submenu(
                        "Move draft", systemImage: "folder",
                        items: [
                            .action("Inbox") { status = "Moved to Inbox" },
                            .action("Archive") { status = "Moved to Archive" },
                        ]),
                    .separator,
                    .action("Close", systemImage: "xmark") {},
                ], isPresented: popup.binding, width: 224, align: .center
            )
            .glassMenuOptions(
                .init(
                    pendingAnnouncement: "Syncing draft",
                    onCheckedChange: { _, on in status = on ? "Draft pinned" : "Draft unpinned" })
            )
            .glassPresentationOptions(.init(style: sheet ? .sheet : .glass))
            Text(status).glassFont(size: 14, weight: .medium).foregroundStyle(.secondary)
        }
    }
}

/// No network request is made. The user controls which simulated submission fails.
private struct AsyncDialogExample: View {
    enum SubmissionError: Error { case offline }
    @State private var dialog = GlassDialogController()
    @State private var offline = false
    @State private var failed = false
    @State private var published = false
    var body: some View {
        GlassDialog(controller: dialog) {
            GlassButton(
                published ? "Published" : "Publish draft",
                systemImage: published ? "check" : "paperplane",
                iconPosition: .start, size: .lg,
                asyncAction: {
                    if published {
                        published = false
                        return
                    }
                    failed = false
                    let response = await dialog.open(payload: "Spring launch")
                    published = response.value == "publish"
                })
        } content: {
            GlassDialogTitle("Publish this draft?")
            GlassDialogDescription("Try publishing a sample draft. Nothing leaves this device.")
            GlassCheckbox(checked: $offline, label: "Fail the next attempt", size: .sm)
                .disabled(dialog.isPending)
            if failed {
                GlassText("The draft is still here. Try again.", size: 14, weight: .medium, lineHeight: 20)
                    .foregroundStyle(.red)
            }
            GlassDialogFooter {
                GlassDialogClose("Cancel")
                GlassDialogClose(
                    dialog.isPending ? "Publishing…" : failed ? "Retry" : "Publish",
                    variant: .solid, result: true, value: "publish", onError: { _ in failed = true },
                    asyncAction: {
                        let reject = offline
                        failed = false
                        try await Task.sleep(for: .seconds(1.6))
                        if reject {
                            offline = false
                            throw SubmissionError.offline
                        }
                    })
            }
        }
        .glassDialogOptions(.init(pendingAnnouncement: "Publishing the draft"))
    }
}
