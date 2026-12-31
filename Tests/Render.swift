import AppKit
import SwiftUI

@main struct Gallery {
    @MainActor static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let demo = Studio(offline: true)
        let marker = PointerMarker()
        let dir = URL(fileURLWithPath: CommandLine.arguments[1])
        func draw<V: View>(
            _ v: V, _ name: String, _ width: CGFloat = 1080, _ height: CGFloat = 710, dark: Bool = false
        ) {
            let size = CGSize(width: width, height: height)
            let view = v.frame(width: width, height: height).environment(\.colorScheme, dark ? .dark : .light)
            let window = NSWindow(
                contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered,
                defer: false)
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let host = NSHostingView(rootView: view)
            window.isReleasedWhenClosed = false
            window.contentView = host
            host.frame = CGRect(origin: .zero, size: size)
            window.setContentSize(size)
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.11))
            host.layoutSubtreeIfNeeded()
            let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(width * 2), pixelsHigh: Int(height * 2),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            rep.size = size
            host.cacheDisplay(in: host.bounds, to: rep)
            try! rep.representation(using: .png, properties: [:])!.write(
                to: dir.appendingPathComponent(name + ".png"))
            print(name, host.bounds)
        }
        func home() -> Home { Home(studio: demo, marker: marker) }
        draw(home(), "main")
        draw(home(), "dark", dark: true)
        draw(home(), "small", 860, 560)
        demo.testingRoute = 0
        draw(home(), "trial")
        demo.testingRoute = nil
        let original = demo.active.links
        var partial = original[0]
        partial.a.start = 0.2
        partial.a.end = 0.75
        demo.commit(partial, index: 0)
        demo.selectedRoute = 0
        draw(home(), "partial")
        demo.updateLinks(original)
        for page in [Page.motion, .settings, .exclusions, .guide] {
            demo.page = page
            draw(home(), page.rawValue)
        }
        draw(
            RouteForm(studio: demo, index: 0, route: demo.active.links[0]).foregroundStyle(Color.textInk).tint(
                Color.accentInk), "edit", 630, 550)
        draw(
            LayoutForm(studio: demo, index: 0, copy: false).foregroundStyle(Color.textInk).tint(
                Color.accentInk), "layout", 415, 300)
        demo.workspace = Workspace(profiles: [DesktopLayout.automatic([DesktopLayout.example[0]])])
        demo.page = .map
        demo.screens = [DesktopLayout.example[0]]
        draw(home(), "single")
    }
}
