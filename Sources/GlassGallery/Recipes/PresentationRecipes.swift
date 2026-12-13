import SwiftUI
import LiquidGlass

// MARK: - glass-dialog-basic

struct RenameBoardExample: View {
    @State private var open = false
    @State private var title = "Spring launch"
    @State private var draft = ""

    var body: some View {
        GlassDialog(isPresented: $open) {
            GlassButton(title, systemImage: "pencil", iconPosition: .start) {
                draft = title
                open = true
            }
        } content: {
            GlassDialogTitle("Rename Board")
            GlassDialogDescription("Everyone on your team will see the new name.")
            TextField("Board name", text: $draft)
            GlassDialogFooter {
                GlassDialogClose("Cancel")
                GlassDialogClose("Save", variant: .solid) { title = draft }
                    .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassPresentationHost()
    }
}

// MARK: - glass-dialog-alert

struct TrashAlertExample: View {
    @State private var dialog = GlassDialogController()
    @State private var count = 3

    var body: some View {
        GlassDialog(controller: dialog, alert: true) {
            GlassButton("Empty trash (\(count))") {
                Task {
                    if await dialog.confirm() { count = 0 }
                }
            }
            .disabled(count == 0)
        } content: {
            GlassDialogIcon { GlassIcon("trash", size: 32) }
            GlassDialogTitle("Empty the trash?")
            GlassDialogDescription("This removes \(count) sample boards.")
            GlassDialogFooter {
                GlassDialogClose("Cancel", result: false)
                GlassDialogClose("Empty Trash", variant: .destructive, result: true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassPresentationHost()
    }
}

// MARK: - glass-dialog-stack

struct SaveChangesExample: View {
    @State private var open = false
    @State private var status = "Close draft"

    var body: some View {
        GlassDialog(isPresented: $open, alert: true) {
            GlassButton(status) { open = true }
        } content: {
            GlassDialogTitle("Save changes to this draft?")
            GlassDialogFooter {
                GlassDialogClose("Cancel")
                GlassDialogClose("Don’t Save", variant: .destructive) { status = "Discarded" }
                GlassDialogClose("Save", variant: .solid) { status = "Saved" }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassPresentationHost()
    }
}

// MARK: - glass-dialog-inline

struct AlbumPreviewExample: View {
    @State private var open = false

    var body: some View {
        GlassDialog(isPresented: $open, inline: true) {
            GlassButton("Album details", systemImage: "info.circle") { open = true }
        } content: {
            GlassDialogTitle("Night Drive")
            GlassDialogDescription("8 tracks · 34 minutes")
            GlassDialogFooter {
                GlassDialogClose("Done", variant: .solid)
            }
        }
        .frame(maxWidth: 460, maxHeight: 360)
        .glassBackdrop {
            LinearGradient(colors: [.purple, .blue], startPoint: .top, endPoint: .bottom)
        }
        .glassPresentationHost()
        .clipShape(RoundedRectangle(cornerRadius: 24))
    }
}

// MARK: - glass-dialog-async

/// The first attempt simulates an error. The dialog stays open for a retry.
struct PublishDraftExample: View {
    @State private var dialog = GlassDialogController()
    @State private var status = "Publish draft"
    @State private var issue: String?
    @State private var failOnce = true

    var body: some View {
        GlassDialog(controller: dialog) {
            GlassButton(
                status,
                asyncAction: {
                    issue = nil
                    let result = await dialog.open()
                    if result.value == "publish" { status = "Published" }
                })
        } content: {
            GlassDialogTitle("Publish this draft?")
            if let issue { Text(issue).foregroundStyle(.red) }
            GlassDialogFooter {
                GlassDialogClose("Cancel")
                GlassDialogClose(
                    dialog.isPending ? "Publishing…" : "Publish", variant: .solid,
                    result: true, value: "publish", onError: { issue = $0.localizedDescription },
                    asyncAction: {
                        issue = nil
                        try await Task.sleep(for: .milliseconds(800))
                        if failOnce {
                            failOnce = false
                            throw URLError(.notConnectedToInternet)
                        }
                    }
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassPresentationHost()
    }
}

// MARK: - glass-dropdown-menu-basic

/// Center the open menu over its trigger.
struct OverlappingMenuExample: View {
    @State private var status = "Draft"

    var body: some View {
        VStack(spacing: 20) {
            GlassDropdownMenu(
                "Options",
                items: [
                    .action("Rename", systemImage: "pencil") { status = "Renamed" },
                    .action("Duplicate", systemImage: "square.on.square") { status = "Duplicated" },
                    .separator,
                    .action("Delete", systemImage: "trash", destructive: true) { status = "Deleted" },
                ], over: .center)
            Text(status)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassPresentationHost()
    }
}

// MARK: - glass-dropdown-menu-stretch

/// A nil overlap lets the panel stretch away and separate from the trigger.
struct StretchingMenuExample: View {
    @State private var status = "Draft"

    var body: some View {
        VStack(spacing: 20) {
            GlassDropdownMenu(
                "Actions",
                items: [
                    .action("Rename", systemImage: "pencil") { status = "Renamed" },
                    .action("Duplicate", systemImage: "square.on.square") { status = "Duplicated" },
                    .separator,
                    .action("Delete", systemImage: "trash", destructive: true) { status = "Deleted" },
                ], over: nil)
            Text(status)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassPresentationHost()
    }
}

// MARK: - glass-dropdown-menu-group

struct GroupedMenuExample: View {
    @State private var status = "Draft"

    var body: some View {
        VStack(spacing: 24) {
            HStack {
                GlassButtonGroup {
                    GlassButtonGroupItem("Archive") { status = "Archived" }
                    GlassButtonGroupItem("Report") { status = "Reported" }
                }
                GlassDropdownMenu(
                    items: [
                        .action("Duplicate") { status = "Duplicated" },
                        .action("Move to Inbox") { status = "Moved" },
                    ], over: .center
                ) { open in
                    GlassButtonGroup {
                        GlassButtonGroupItem(action: { open.wrappedValue.toggle() }) {
                            GlassIcon("ellipsis", size: 16)
                        }
                        .glassMenuTrigger()
                        .accessibilityLabel("More")
                    }
                }
            }
            Text(status)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassPresentationHost()
    }
}

// MARK: - glass-menu-basic

struct LibraryMenuExample: View {
    @State private var status = "Draft"

    var body: some View {
        VStack(spacing: 20) {
            GlassMenu(
                "More", systemImage: "ellipsis",
                items: [
                    .action("Save", systemImage: "heart") { status = "Saved" },
                    .submenu(
                        "Move to", systemImage: "folder",
                        items: [
                            .action("Favorites") { status = "In Favorites" },
                            .action("Archive") { status = "Archived" },
                        ]),
                    .separator,
                    .action("Remove", systemImage: "trash", destructive: true) { status = "Removed" },
                ])
            Text(status)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassPresentationHost()
    }
}

// MARK: - glass-menu-options

struct ViewMenuExample: View {
    @State private var sidebar = true
    @State private var preview = false
    @State private var sort = "name"

    var body: some View {
        GlassMenu(
            "View",
            items: [
                .group(
                    "Show",
                    items: [
                        .checkbox("Sidebar", checked: $sidebar),
                        .checkbox("Preview", checked: $preview),
                    ]),
                .separator,
                .group(
                    "Sort by",
                    items: [
                        .radio("Name", value: "name", selection: $sort),
                        .radio("Date modified", value: "date", selection: $sort),
                        .radio("Size", value: "size", selection: $sort),
                    ]),
            ], width: 224, align: .center
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassPresentationHost()
    }
}

// MARK: - glass-menu-sides

struct MenuPlacementExample: View {
    @State private var status = "Draft"
    private var items: [GlassMenuItem] {
        [
            .action("Duplicate") { status = "Duplicated" },
            .action("Archive") { status = "Archived" },
        ]
    }

    var body: some View {
        VStack(spacing: 18) {
            GlassMenu("Above", items: items, side: .top, align: .center)
            HStack {
                GlassMenu("Left", items: items, side: .left, align: .center)
                GlassMenu("Right", items: items, side: .right, align: .center)
            }
            GlassMenu("Below", items: items, side: .bottom, align: .center)
            Text(status)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassPresentationHost()
    }
}

// MARK: - glass-menu-commands

struct CommandMenuExample: View {
    @State private var status = "Draft"
    @State private var sheet = false
    @State private var pinned = false

    var body: some View {
        VStack(spacing: 18) {
            Toggle("Use a sheet", isOn: $sheet).fixedSize()
            GlassMenu(
                "Commands",
                items: [
                    .asyncAction("Sync", shortcut: "Mod+Shift+S") {
                        try await Task.sleep(for: .milliseconds(750))
                        status = "Synced"
                    },
                    .checkbox("Pin draft", checked: $pinned),
                ], width: 224
            )
            .glassMenuOptions(.init(pendingAnnouncement: "Syncing draft"))
            .glassPresentationOptions(.init(style: sheet ? .sheet : .glass))
            Text(status)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassPresentationHost()
    }
}

// MARK: - glass-popover-basic

struct ReminderExample: View {
    @State private var open = false
    @State private var choice = "Remind me"

    var body: some View {
        GlassPopover(isPresented: $open) {
            GlassPopoverTrigger(choice, systemImage: "alarm", isPresented: $open)
        } content: {
            GlassPopoverTitle("Remind me")
            GlassPopoverDescription("Choose a reminder time.")
            ForEach(["In an hour", "Tomorrow", "Next week"], id: \.self) { time in
                GlassPopoverClose(time) { choice = time }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassPresentationHost()
    }
}
