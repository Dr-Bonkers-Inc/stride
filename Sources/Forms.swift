import SwiftUI

struct Confirm: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let message: String
    let action: String
    let destructive: Bool
    let accept: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(title).font(.title2.bold())
            Text(message).foregroundStyle(Color.subtle).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(ActionStyle()).keyboardShortcut(.cancelAction)
                Button(action, action: accept).buttonStyle(ActionStyle(primary: true, danger: destructive))
                    .keyboardShortcut(.defaultAction)
            }
        }.padding(25).frame(width: 410).background(Color.paper)
    }
}

struct LayoutForm: View {
    @ObservedObject var studio: Studio
    let index: Int?
    let copy: Bool
    @State var name: String
    @State var priority: Int
    @FocusState private var focus: Bool
    init(studio: Studio, index: Int?, copy: Bool) {
        self.studio = studio
        self.index = index
        self.copy = copy
        let existing = index.map { studio.workspace.profiles[$0].name }
        let title =
            existing.map { copy ? studio.workspace.unique($0 + " copy") : $0 }
            ?? studio.workspace.unique("New desk")
        _name = State(initialValue: title)
        _priority = State(initialValue: studio.workspace.priority[existing ?? ""] ?? 10)
    }
    var duplicate: Bool {
        let text = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !copy, let index, studio.workspace.profiles[index].name == text { return false }
        return studio.workspace.unique(text) != text
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(index == nil ? "New layout" : copy ? "Duplicate layout" : "Edit layout").font(.title2.bold())
            TextField("Layout name", text: $name).focused($focus).textFieldStyle(.roundedBorder).controlSize(
                .large)
            if duplicate {
                Text("Choose a name you haven’t used.").foregroundStyle(.red)
            } else if name.count > 48 {
                Text("Use up to 48 characters.").foregroundStyle(.red)
            }
            HStack {
                Text("Priority")
                Spacer()
                Text("\(priority)").monospacedDigit()
                Stepper("Priority", value: $priority, in: 1...99).labelsHidden()
            }
            Text("If more than one layout matches when displays reconnect, the higher priority wins.")
                .foregroundStyle(Color.subtle).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { studio.sheet = nil }.buttonStyle(ActionStyle()).keyboardShortcut(
                    .cancelAction)
                Button(index == nil || copy ? "Create" : "Save") {
                    studio.editLayout(name: name, index: index, copy: copy, priority: priority)
                }.buttonStyle(ActionStyle(primary: true)).keyboardShortcut(.defaultAction)
                    .disabled(
                        duplicate || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || name.count > 48)
            }
        }.padding(25).frame(width: 415).background(Color.paper).onAppear { focus = true }
    }
}

struct RangeRail: View {
    @Binding var edge: Edge
    let color: Color
    @State private var movingStart: Bool?
    var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width - 14)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.rule).frame(height: 6)
                Capsule().fill(color).frame(width: width * (edge.end - edge.start), height: 6).offset(
                    x: 7 + width * edge.start)
                ForEach([edge.start, edge.end].indices, id: \.self) { i in
                    Circle().fill(Color.paper).overlay(Circle().strokeBorder(color, lineWidth: 2.5)).frame(
                        width: 14, height: 14
                    ).offset(x: (i == 0 ? edge.start : edge.end) * width)
                }
            }.frame(height: 23).contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { event in
                        let start = (event.startLocation.x - 7) / width
                        if movingStart == nil { movingStart = abs(edge.start - start) < abs(edge.end - start) }
                        let fraction = ((event.location.x - 7) / width * 1000).rounded() / 1000
                        if movingStart == true {
                            edge.start = max(0, min(edge.end - 0.002, fraction))
                        } else {
                            edge.end = min(1, max(edge.start + 0.002, fraction))
                        }
                    }.onEnded { _ in movingStart = nil })
        }.frame(height: 23)
    }
}
private struct EndpointForm: View {
    let title: String
    let layout: Profile
    let index: Int?
    @Binding var edge: Edge
    let hue: Color
    func choose(_ id: Int, _ side: Side) {
        edge = layout.freeEdge(id, side, excluding: index) ?? Edge(display: id, side: side)
    }
    func number(_ start: Bool) -> some View {
        let v = Binding<Int>(
            get: {
                Int(((start ? edge.start : edge.end) * CGFloat(length)).rounded())
            },
            set: { new in
                if start {
                    edge.start = max(0, min(edge.end - 1 / CGFloat(length), Double(new) / Double(length)))
                } else {
                    edge.end = min(1, max(edge.start + 1 / CGFloat(length), Double(new) / Double(length)))
                }
            })
        return HStack(spacing: 3) {
            TextField(start ? "Start" : "End", value: v, format: .number.grouping(.never))
                .frame(width: 59).textFieldStyle(.roundedBorder).monospacedDigit().multilineTextAlignment(
                    .trailing)
            Stepper(start ? "Start" : "End", value: v, in: 0...length).labelsHidden()
        }
    }
    var length: Int {
        guard let r = layout.monitor(edge.display)?.bounds else { return 1 }
        return max(1, Int(edge.side.isVertical ? r.height : r.width) - 1)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(title).font(.headline)
            Picker("Display", selection: Binding(get: { edge.display }, set: { choose($0, edge.side) })) {
                ForEach(layout.monitors, id: \.id) { m in Text(m.title).tag(m.id) }
            }.labelsHidden().frame(maxWidth: .infinity)
            Picker("Edge", selection: Binding(get: { edge.side }, set: { choose(edge.display, $0) })) {
                ForEach(Side.allCases, id: \.self) { s in Text(s.label + " edge").tag(s) }
            }.labelsHidden().frame(maxWidth: .infinity)
            LineRule().padding(.vertical, 1)
            HStack {
                Text(edge.span).foregroundStyle(Color.subtle).font(.callout)
                Spacer()
                Button("Reset") {
                    edge.start = 0
                    edge.end = 1
                }.buttonStyle(.plain).foregroundStyle(Color.accentInk).font(.callout)
            }
            RangeRail(edge: $edge, color: hue)
            HStack(spacing: 6) {
                number(true)
                Spacer()
                Text("to").foregroundStyle(Color.subtle)
                Spacer()
                number(false)
            }
            Text("Points from " + (edge.side.isVertical ? "top" : "left") + " · 0–\(length)").font(.caption)
                .foregroundStyle(Color.subtle)
        }.padding(16).frame(maxWidth: .infinity).background(Color.field, in: RoundedRectangle(cornerRadius: 12))
    }
}

struct RouteForm: View {
    @ObservedObject var studio: Studio
    let index: Int?
    @State var route: Link
    @State private var confirmDelete = false
    var body: some View {
        let issue = studio.active.problem(route, editing: index)
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(index == nil ? "Add a route" : "Edit route").font(
                    .system(size: 22, weight: .bold, design: .rounded))
                Spacer()
                ForEach(DesktopLayout.swatches, id: \.self) { hex in
                    Button {
                        route.color = hex
                    } label: {
                        Circle().fill(Color(hex: hex)).frame(width: 19, height: 19)
                            .overlay {
                                if hex == route.color {
                                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(.white)
                                }
                            }
                    }.buttonStyle(.plain).accessibilityLabel("Route colour " + hex)
                }
            }
            Text("Connect two edges in both directions. Drag the handles to use just part of an edge.")
                .foregroundStyle(Color.subtle)
            HStack(spacing: 12) {
                EndpointForm(
                    title: "First edge", layout: studio.active, index: index, edge: $route.a,
                    hue: Color(hex: route.color))
                Button {
                    let previous = route.a
                    route.a = route.b
                    route.b = previous
                } label: {
                    Image(systemName: "arrow.left.arrow.right").font(.system(size: 17, weight: .medium))
                }.buttonStyle(.plain).foregroundStyle(Color.accentInk).help("Swap endpoints")
                EndpointForm(
                    title: "Second edge", layout: studio.active, index: index, edge: $route.b,
                    hue: Color(hex: route.color))
            }
            Toggle("Reverse the landing position", isOn: $route.inverted).toggleStyle(.switch).controlSize(
                .small)
            Text(
                issue
                    ?? (route.inverted
                        ? "Moving from the start lands at the far end."
                        : "Moving a quarter of the way along one edge lands a quarter of the way along the other.")
            )
            .foregroundStyle(issue == nil ? Color.subtle : Color.red).font(.callout).frame(
                maxWidth: .infinity, minHeight: 30, alignment: .leading)
            LineRule()
            HStack {
                if let index {
                    Button("Remove route", role: .destructive) { confirmDelete = true }.buttonStyle(
                        ActionStyle(danger: true)
                    )
                    .confirmationDialog("Remove this route?", isPresented: $confirmDelete) {
                        Button("Remove route", role: .destructive) { studio.removeRoute(index) }
                    }
                }
                Spacer()
                Button("Cancel") { studio.sheet = nil }.buttonStyle(ActionStyle()).keyboardShortcut(
                    .cancelAction)
                Button(index == nil ? "Add route" : "Save changes") {
                    NSApp.keyWindow?.makeFirstResponder(nil)
                    studio.commit(route, index: index)
                }.buttonStyle(ActionStyle(primary: true)).keyboardShortcut(.defaultAction).disabled(
                    issue != nil)
            }
        }.padding(24).frame(width: 630).background(Color.paper)
    }
}
