import ServiceManagement
import SwiftUI

struct PreferencesPage: View {
    @ObservedObject var studio: Studio
    var subtitle: String {
        switch studio.page {
        case .motion: return "Choose how your pointer moves between displays."
        case .exclusions: return "Pause routes automatically while a selected app is in front."
        case .settings: return "Access, login and window behaviour."
        case .guide: return "A quick tour of your display map."
        default: return ""
        }
    }
    private func setting(
        _ title: String, _ hint: String, _ path: WritableKeyPath<Workspace, Bool>,
        onChange: @escaping () -> Void = {}
    ) -> some View {
        toggle(
            title, hint,
            Binding(
                get: { studio.workspace[keyPath: path] },
                set: { value in
                    studio.workspace[keyPath: path] = value
                    studio.save()
                    onChange()
                }))
    }
    private func toggle(_ title: String, _ hint: String, _ binding: Binding<Bool>) -> some View {
        HStack(alignment: .center, spacing: 32) {
            paragraph(title, hint)
            Toggle(title, isOn: binding).toggleStyle(.switch).labelsHidden()
        }.frame(maxWidth: .infinity).padding(.vertical, 16)
    }
    private func paragraph(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 14, weight: .semibold))
            Text(text).foregroundStyle(Color.subtle).fixedSize(horizontal: false, vertical: true).lineSpacing(2)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: studio.page.rawValue, subtitle: subtitle) { EmptyView() }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    LineRule()
                    switch studio.page {
                    case .motion: movement
                    case .settings: settings
                    case .exclusions: exclusions
                    case .guide: guide
                    default: EmptyView()
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 28).padding(.bottom, 24)
            }.id(studio.page)
        }
    }
    private var movement: some View {
        Group {
            toggle(
                "Smooth fast crossings",
                "During a steady swipe, transfer up to one movement early in the shared area. Turn this off to stop precisely beside a screen edge.",
                Binding(
                    get: { studio.workspace.smoothCrossings ?? true },
                    set: { v in
                        studio.workspace.smoothCrossings = v
                        studio.save()
                        studio.apply()
                    }))
            LineRule()
            setting(
                "Drag across displays",
                "Use routes when dragging a window or file. Drags wait for actual edge contact.", \.dragging
            ) { studio.apply() }
            LineRule()
            HStack(spacing: 25) {
                paragraph(
                    "Minimum movement",
                    "Points of outward movement per event. Set zero to support slow crossings. Native macOS crossings are still possible."
                )
                Text("\(Int(studio.workspace.threshold)) pt").font(.body.monospacedDigit())
                Stepper(
                    "Minimum movement",
                    value: Binding(
                        get: { studio.workspace.threshold },
                        set: { v in
                            studio.workspace.threshold = v
                            studio.save()
                            studio.apply()
                        }), in: 0...100, step: 1
                ).labelsHidden()
            }.padding(.vertical, 18)
            LineRule()
            setting(
                "Live pointer on map",
                "Show the current position when the map is visible. Preview updates stop when the window closes.",
                \.preview
            ) { studio.onPreviewChange?() }
            LineRule()
            HStack {
                Spacer()
                Button("Restore movement defaults") {
                    studio.workspace.smoothCrossings = true
                    studio.workspace.dragging = true
                    studio.workspace.threshold = 0
                    studio.workspace.preview = true
                    studio.apply()
                    studio.onPreviewChange?()
                    studio.save()
                }.buttonStyle(ActionStyle())
            }.padding(.vertical, 18)
        }
    }
    private var settings: some View {
        Group {
            HStack(spacing: 19) {
                Image(systemName: studio.permitted ? "checkmark.shield.fill" : "lock.shield").font(
                    .system(size: 30)
                ).foregroundStyle(Color.accentInk)
                paragraph(
                    studio.permitted ? "Pointer access enabled" : "Allow pointer access",
                    "Stride needs macOS Accessibility permission to move the pointer across a route. The engine handles mouse movement and dragging."
                )
                if !studio.permitted {
                    Button("Open Accessibility") { studio.askPermission() }.buttonStyle(
                        ActionStyle(primary: true))
                } else {
                    Button("Check access") {
                        studio.reviewAccess()
                        studio.apply()
                    }.buttonStyle(ActionStyle())
                }
            }.padding(18).background(Color.field, in: RoundedRectangle(cornerRadius: 12)).padding(.vertical, 17)
            if !studio.permitted {
                Text(
                    "Turn on Stride in System Settings, then return here to start routing. If an older build is listed, macOS may require removing it and adding this copy."
                ).foregroundStyle(Color.subtle).fixedSize(horizontal: false, vertical: true).padding(
                    .bottom, 15)
            }
            LineRule()
            toggle(
                "Start at login", "Run in the menu bar without opening this window.",
                Binding(get: { studio.login }, set: { studio.changeLogin($0) }))
            if studio.waitingForLogin {
                Button("Approve in Login Items…") { SMAppService.openSystemSettingsLoginItems() }.buttonStyle(
                    ActionStyle())
            }
            LineRule()
            setting(
                "Keep window in front", "Leave Stride visible above other apps while editing.", \.alwaysOnTop
            ) { studio.onRefresh?() }
            LineRule()
            HStack(spacing: 20) {
                paragraph(
                    "Layout data", "Layouts and app rules are stored on this Mac. Changes save automatically.")
                Button("Show in Finder") {
                    studio.save()
                    NSWorkspace.shared.open(Workspace.folder)
                }.buttonStyle(ActionStyle()).disabled(studio.offline)
            }.padding(.vertical, 18)
            LineRule()
            HStack(spacing: 11) {
                BrandMark().frame(width: 30, height: 30)
                Text("Stride").font(.system(size: 16, weight: .bold, design: .rounded))
                Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "2.0")
                    .foregroundStyle(Color.subtle)
                Spacer()
                Button("Quit Stride") { NSApp.terminate(nil) }.buttonStyle(ActionStyle())
            }.padding(.vertical, 19)
        }
    }
    private var exclusions: some View {
        Group {
            HStack(spacing: 24) {
                paragraph(
                    "Pause for an app",
                    "Useful for games, remote desktops and drawing tools. Switch away to resume your routes.")
                Button {
                    studio.addRule()
                } label: {
                    Label("Choose app", systemImage: "plus")
                }.buttonStyle(ActionStyle(primary: true))
            }.padding(.vertical, 20)
            LineRule()
            if studio.workspace.pausedApps.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "square.stack.3d.up").font(.system(size: 36, weight: .light))
                        .foregroundStyle(Color.accentInk)
                    Text("No app rules yet").font(.headline)
                    Text("Your routes apply across all apps.").foregroundStyle(Color.subtle)
                }.padding(.vertical, 58).frame(maxWidth: .infinity).background(
                    Color.field, in: RoundedRectangle(cornerRadius: 15)
                ).padding(.top, 22)
            }
            ForEach(studio.workspace.pausedApps, id: \.self) { id in
                let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
                HStack(spacing: 12) {
                    if let url {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(
                            width: 28, height: 28)
                    }
                    Text(url?.deletingPathExtension().lastPathComponent ?? id)
                    Spacer()
                    SmallIcon("minus.circle", "Remove rule") {
                        studio.workspace.pausedApps.removeAll { $0 == id }
                        studio.save()
                        studio.apply()
                    }
                }.padding(.vertical, 13)
                LineRule()
            }
        }
    }
    private var guide: some View {
        Group {
            paragraph(
                "01   Match your screens",
                "Choose Identify on the map. Each screen shows its number. Stride finds neighbouring edges and links them when you connect a new arrangement."
            ).padding(.vertical, 17)
            LineRule()
            paragraph(
                "02   Trace a route",
                "Each coloured line works both ways. Preview a route and move the slider to see the two landing points. The same fraction of the linked range carries across."
            ).padding(.vertical, 17)
            LineRule()
            paragraph(
                "03   Connect an edge",
                "Choose Add route or drag between free edges. Edit a route to narrow its range, change its colour or reverse the landing direction. To divide an edge, shorten an existing route and add another in the free space."
            ).padding(.vertical, 17)
            LineRule()
            paragraph(
                "04   Arrange the map",
                "Drag empty space to pan and pinch to zoom. Moving a display changes the drawing only. Change the real layout under macOS Displays."
            ).padding(.vertical, 17)
            LineRule()
            paragraph(
                "05   Keep routing available",
                "Close the window to keep Stride in the menu bar. Use its icon to pause, identify screens or quit. Run only one pointer-routing utility at a time."
            ).padding(.vertical, 17)
            LineRule()
            Text("Keyboard shortcuts").font(.headline).padding(.vertical, 16)
            ForEach(
                [
                    "New layout|⌘ N", "Identify displays|⌘ I", "Pause or resume|⌘ E", "Fit map|⌘ 0",
                    "Zoom in or out|⌘ =   /   ⌘ −", "Undo or redo|⌘ Z   /   ⇧ ⌘ Z", "Settings|⌘ ,", "Quit|⌘ Q",
                ], id: \.self
            ) { item in
                HStack {
                    Text(item.components(separatedBy: "|")[0])
                    Spacer()
                    Text(item.components(separatedBy: "|")[1]).foregroundStyle(Color.subtle)
                }.padding(.vertical, 6)
            }
        }
    }
}
