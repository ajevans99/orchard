import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// An app's icon. Its place in the row stays empty until the icon is drawn.
struct AppIcon: View {
    let bundleIdentifier: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let icon = AppIcons.Icon(bundleIdentifier: bundleIdentifier, isDark: colorScheme == .dark)
        ZStack {
            Color.clear
            if let image = AppIcons.shared.images[icon] {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
            }
        }
        .task(id: icon) { AppIcons.shared.draw(icon) }
    }
}

/// App icons, each drawn once and away from the main thread. macOS's icon service can be slow or not
/// answer at all, and if Orchard waited for it, window outlines and `orchard` commands would stop too.
@Observable
final class AppIcons {
    nonisolated struct Icon: Hashable {
        let bundleIdentifier: String
        /// Apps can have a different icon in dark mode.
        let isDark: Bool
    }

    static let shared = AppIcons()

    private(set) var images: [Icon: CGImage] = [:]
    @ObservationIgnored private var requested: Set<Icon> = []
    @ObservationIgnored private let queue = DispatchQueue(
        label: "us.atlasapps.orchardapp.app-icons",
        qos: .userInitiated
    )

    func draw(_ icon: Icon) {
        guard requested.insert(icon).inserted else { return }
        queue.async {
            let image = Self.image(of: icon)
            DispatchQueue.main.async { self.images[icon] = image }
        }
    }

    private nonisolated static func image(of icon: Icon) -> CGImage? {
        let workspace = NSWorkspace.shared
        let source = NSRunningApplication
            .runningApplications(withBundleIdentifier: icon.bundleIdentifier).first?.icon
            ?? workspace.urlForApplication(withBundleIdentifier: icon.bundleIdentifier)
            .map { workspace.icon(forFile: $0.path) }
            ?? workspace.icon(for: .applicationBundle)
        var image: CGImage?
        NSAppearance(named: icon.isDark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
            // Larger than any row needs, even on a Retina display.
            var frame = NSRect(x: 0, y: 0, width: 64, height: 64)
            image = source.cgImage(forProposedRect: &frame, context: nil, hints: nil)
        }
        return image
    }
}
