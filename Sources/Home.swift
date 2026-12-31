import AppKit
import SwiftUI

struct Home: View {
    @ObservedObject var studio: Studio
    let marker: PointerMarker
    var body: some View {
        HStack(spacing: 0) {
            NavigationRail(studio: studio).frame(width: 206)
            VStack(spacing: 0) {
                if let warning = studio.warning {
                    HStack {
                        Image(systemName: "exclamationmark.triangle")
                        Text(warning)
                        Spacer()
                        SmallIcon("xmark", "Dismiss") { studio.warning = nil }
                    }.padding(.horizontal, 18).padding(.vertical, 6).background(.orange.opacity(0.16))
                }
                switch studio.page {
                case .map: MapPage(studio: studio, marker: marker)
                default: PreferencesPage(studio: studio)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.paper)
        }
        .background(Color.rail).foregroundStyle(Color.textInk).tint(Color.accentInk)
        .frame(minWidth: 860, minHeight: 560)
        .sheet(item: $studio.sheet) { item in
            Group {
                switch item {
                case .link(let id, let link): RouteForm(studio: studio, index: id, route: link)
                case .layout(let id, let copy): LayoutForm(studio: studio, index: id, copy: copy)
                case .removeLayout(let id):
                    Confirm(
                        title: "Remove this layout?",
                        message: "“" + studio.workspace.profiles[id].name
                            + "” and its routes will be removed from this Mac.", action: "Remove",
                        destructive: true
                    ) { studio.removeLayout(id) }
                case .automatic:
                    Confirm(
                        title: "Rebuild the routes?",
                        message:
                            "Replace this layout’s routes with connections between adjacent displays. You can undo this with ⌘Z.",
                        action: "Rebuild", destructive: false
                    ) { studio.restoreAutomatic() }
                }
            }.foregroundStyle(Color.textInk).tint(Color.accentInk)
        }
    }
}

private struct NavigationRail: View {
    @ObservedObject var studio: Studio
    private func navigation(_ page: Page) -> some View {
        let active = page == studio.page
        return Button {
            studio.show(page)
        } label: {
            HStack(spacing: 11) {
                Image(systemName: page.icon).frame(width: 19).font(.system(size: 15, weight: .medium))
                Text(page.rawValue).font(.system(size: 13.5, weight: active ? .semibold : .medium))
                Spacer()
            }.padding(.horizontal, 12).frame(height: 37).foregroundStyle(
                active ? Color.accentInk : Color.subtle
            )
            .background(active ? Color.highlight : Color.clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) {
                BrandMark().frame(width: 32, height: 32)
                Text("Stride").font(.system(size: 23, weight: .bold, design: .rounded)).tracking(-0.6)
            }.padding(.leading, 9).padding(.bottom, 24).padding(.top, 23)
            navigation(.map)
            navigation(.motion)
            navigation(.exclusions)
            LineRule().padding(.horizontal, 5).padding(.vertical, 15)
            HStack {
                Text("Layouts").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.subtle)
                Spacer()
                SmallIcon("plus", "Create layout") { studio.sheet = .layout(nil, false) }
            }.padding(.leading, 12).padding(.trailing, 3)
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(Array(studio.workspace.profiles.enumerated()), id: \.offset) { i, layout in
                        let selected = studio.workspace.current == i
                        HStack(spacing: 3) {
                            Button {
                                studio.switchTo(i)
                            } label: {
                                HStack(spacing: 9) {
                                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(selected ? Color.accentInk : Color.faint)
                                        .font(.system(size: 14))
                                    Text(layout.name).lineLimit(1).font(
                                        .system(size: 13, weight: selected ? .semibold : .regular))
                                    Spacer(minLength: 0)
                                }.padding(.leading, 10).frame(height: 36).contentShape(Rectangle())
                            }.buttonStyle(.plain).help(
                                layout.fits(studio.screens)
                                    ? "Use this layout" : "Edit offline. Routing will pause.")
                            if !layout.fits(studio.screens) {
                                Image(systemName: "cable.connector.slash").font(.caption).foregroundStyle(
                                    Color.faint
                                ).help("Different displays")
                            }
                            Menu {
                                Button("Rename or set priority…") { studio.sheet = .layout(i, false) }
                                Button("Duplicate…") { studio.sheet = .layout(i, true) }
                                Divider()
                                Button("Remove…", role: .destructive) { studio.sheet = .removeLayout(i) }
                                    .disabled(studio.workspace.profiles.count < 2)
                            } label: {
                                Image(systemName: "ellipsis").frame(width: 21, height: 20)
                            }
                            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().padding(
                                .trailing, 7
                            ).help("Layout options")
                        }
                        .background(selected ? Color.paper : Color.clear, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8).strokeBorder(
                                selected ? Color.rule : Color.clear, lineWidth: 1))
                    }
                }
            }
            navigation(.guide)
            navigation(.settings)
            LineRule().padding(.horizontal, 5).padding(.vertical, 12)
            Button {
                studio.show(.settings)
            } label: {
                HStack(spacing: 8) {
                    Circle().fill(
                        studio.live ? Color(hex: "23A476") : (studio.permitted ? Color.faint : Color.orange)
                    ).frame(width: 8, height: 8)
                    Text(studio.status).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.subtle)
                    Spacer()
                    if !studio.permitted { Image(systemName: "arrow.up.right").font(.caption) }
                }.padding(.horizontal, 12).padding(.bottom, 18)
            }.buttonStyle(.plain)
        }.padding(.horizontal, 13).frame(maxHeight: .infinity, alignment: .top).background(Color.rail)
    }
}

private struct MapPage: View {
    @ObservedObject var studio: Studio
    let marker: PointerMarker
    var subtitle: String {
        let n = studio.active.monitors.count
        return "\(n) display" + (n == 1 ? "" : "s") + (studio.compatible ? " connected" : " in saved layout")
    }
    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: studio.active.name, subtitle: subtitle) {
                if !studio.compatible {
                    Button("Use connected displays") { studio.scan() }.buttonStyle(ActionStyle(primary: true))
                } else if !studio.permitted {
                    Button {
                        studio.show(.settings)
                    } label: {
                        Label("Set up access", systemImage: "lock.open")
                    }.buttonStyle(ActionStyle(primary: true))
                } else if studio.active.links.isEmpty {
                    if studio.active.monitors.count == 1 {
                        Button("Wrap edges") { studio.propose() }.buttonStyle(ActionStyle())
                    } else if !DesktopLayout.automatic(studio.active.monitors).links.isEmpty {
                        Button("Auto-connect") { studio.restoreAutomatic() }.buttonStyle(ActionStyle())
                    }
                } else {
                    Button {
                        studio.toggle()
                    } label: {
                        Label(
                            studio.workspace.enabled ? "Pause" : "Enable",
                            systemImage: studio.workspace.enabled ? "pause.fill" : "play.fill")
                    }
                    .buttonStyle(ActionStyle(primary: !studio.workspace.enabled)).help("Toggle routing (⌘E)")
                }
            }
            if !studio.compatible {
                Text("Editing offline. Select a connected layout to resume pointer movement.")
                    .font(.callout).foregroundStyle(Color.subtle).padding(.bottom, 9)
            }
            GeometryReader { geo in
                VStack(alignment: .leading, spacing: 0) {
                    Atlas(studio: studio, marker: marker)
                        .frame(height: max(238, min(455, geo.size.height * 0.55)))
                    if let index = studio.testingRoute, studio.active.links.indices.contains(index) {
                        TrialStrip(studio: studio, link: studio.active.links[index])
                    } else {
                        HStack(spacing: 8) {
                            Text("Routes").font(.system(size: 19, weight: .semibold, design: .rounded))
                            Text("\(studio.active.links.count)").font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Color.subtle).monospacedDigit()
                            Spacer()
                            Menu {
                                Button("Connect adjacent displays…") { studio.sheet = .automatic }.disabled(
                                    DesktopLayout.automatic(studio.active.monitors).links.isEmpty)
                                Button("Detect displays") { studio.scan() }.disabled(studio.offline)
                                Button("Reset map positions") { studio.resetPositions() }
                                Divider()
                                Button("Undo") { studio.undo(false) }.disabled(studio.undoList.isEmpty)
                                Button("Redo") { studio.undo(true) }.disabled(studio.redoList.isEmpty)
                                Button("Open macOS Displays…") {
                                    NSWorkspace.shared.open(
                                        URL(
                                            string:
                                                "x-apple.systempreferences:com.apple.Displays-Settings.extension"
                                        )!)
                                }
                            } label: {
                                Image(systemName: "ellipsis.circle").font(.system(size: 18)).frame(
                                    width: 25, height: 25)
                            }
                            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help(
                                "Route options")
                            Button {
                                studio.propose()
                            } label: {
                                Label("Add route", systemImage: "plus")
                            }.buttonStyle(ActionStyle(primary: true)).disabled(studio.active.monitors.isEmpty)
                        }.padding(.top, 20).padding(.bottom, 12)
                        LineRule()
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                if studio.active.links.isEmpty {
                                    HStack(alignment: .center, spacing: 14) {
                                        Image(systemName: "arrow.left.and.right").font(.title).foregroundStyle(
                                            Color.accentInk)
                                        VStack(alignment: .leading, spacing: 5) {
                                            Text(
                                                studio.active.monitors.count == 1
                                                    ? "One display connected" : "Connect two edges"
                                            ).fontWeight(.semibold)
                                            Text(
                                                studio.active.monitors.count == 1
                                                    ? "Add a second display or connect opposite edges to wrap around this one."
                                                    : "Use Add route or drag between the edges you want to join."
                                            ).foregroundStyle(Color.subtle)
                                        }
                                        Spacer()
                                    }.padding(.vertical, 24)
                                }
                                ForEach(Array(studio.active.links.enumerated()), id: \.offset) { index, route in
                                    RouteRow(studio: studio, index: index, route: route)
                                    LineRule()
                                }
                            }
                        }
                    }
                }
            }.padding(.horizontal, 28).padding(.bottom, 16)
        }
    }
}
private struct RouteRow: View {
    @ObservedObject var studio: Studio
    let index: Int
    let route: Link
    private func end(_ e: Edge) -> some View {
        HStack(spacing: 10) {
            RowIcon(id: e.display, primary: studio.active.monitor(e.display)?.isMain == true)
            VStack(alignment: .leading, spacing: 3) {
                Text(studio.title(e.display)).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(e.side.label + " edge" + (e.whole ? "" : "  ·  " + e.span)).foregroundStyle(Color.subtle)
                    .font(.system(size: 12)).lineLimit(1)
            }
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity)
    }
    var body: some View {
        HStack(spacing: 14) {
            Button {
                studio.edit(index)
            } label: {
                HStack(spacing: 14) {
                    end(route.a)
                    Image(systemName: route.inverted ? "arrow.triangle.swap" : "arrow.left.and.right")
                        .font(.system(size: 16, weight: .medium)).foregroundStyle(Color(hex: route.color))
                        .frame(width: 40).padding(.trailing, 17)
                    end(route.b)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).help("Edit this route")
            Button {
                studio.testingRoute = index
                studio.testPosition = 0.15
            } label: {
                Label("Preview", systemImage: "play.circle").font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.accentInk)
            }.buttonStyle(.plain)
            SmallIcon("slider.horizontal.3", "Edit route") { studio.edit(index) }
        }
        .padding(.horizontal, 7).frame(height: 65)
        .background(studio.selectedRoute == index ? Color.rail.opacity(0.65) : Color.clear)
        .onHover { studio.selectedRoute = $0 ? index : nil }
    }
}
private struct TrialStrip: View {
    @ObservedObject var studio: Studio
    let link: Link
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                HStack {
                    Text("Route preview").font(.system(size: 19, weight: .semibold, design: .rounded))
                    Spacer()
                    Button("Done") {
                        studio.testingRoute = nil
                        studio.selectedRoute = nil
                    }.buttonStyle(ActionStyle(primary: true))
                }
                if let (a, b) = link.location(studio.testPosition, in: studio.active) {
                    HStack {
                        endpoint(link.a, a)
                        Spacer()
                        Image(systemName: "arrow.right").foregroundStyle(Color(hex: link.color))
                        Spacer()
                        endpoint(link.b, b)
                    }
                }
                HStack {
                    Text("0%")
                    Slider(value: $studio.testPosition, in: 0...1).tint(Color(hex: link.color))
                    Text("100%")
                    Text("\(Int((studio.testPosition*100).rounded()))%").monospacedDigit().bold().frame(
                        width: 46)
                }
                Text("Drag the slider to check where you’ll land. The system pointer stays under your control.")
                    .font(.callout).foregroundStyle(Color.subtle)
            }.padding(.top, 17)
        }
    }
    func endpoint(_ e: Edge, _ p: CGPoint) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(studio.title(e.display) + " · " + e.side.label).fontWeight(.medium)
            Text("x  \(Int(p.x))      y  \(Int(p.y))").monospacedDigit().foregroundStyle(Color.subtle)
        }
    }
}
