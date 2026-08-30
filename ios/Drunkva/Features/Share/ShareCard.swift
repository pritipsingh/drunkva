import CoreGraphics
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// The 9:16 card that gets posted to a story.
///
/// Laid out at 360x640 points and rendered at 3x, which lands on 1080x1920 - the
/// size Instagram wants for a full-bleed story background.
@MainActor
struct ShareCardView: View {
    var session: DrinkSession
    /// The night's photo, already decoded. Nil falls back to the aurora.
    var photo: PlatformImage?
    var athletePhoto: PlatformImage?

    var body: some View {
        ZStack {
            background

            VStack(alignment: .leading, spacing: 0) {
                header
                Spacer(minLength: 0)
                headline
                Spacer().frame(height: 22)
                stats
                Spacer().frame(height: 18)
                if !session.bacCurve.isEmpty { curve }
                Spacer().frame(height: 20)
                footer
            }
            .padding(28)
        }
        .frame(width: 360, height: 640)
        .background(Ink.void)
    }

    private var background: some View {
        ZStack {
            Ink.void

            if let photo {
                Image(platform: photo)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 360, height: 640)
                    .clipped()
                    .overlay(
                        // Keep the type readable over whatever the photo happens to be.
                        LinearGradient(
                            colors: [
                                Ink.void.opacity(0.70),
                                Ink.void.opacity(0.28),
                                Ink.void.opacity(0.94),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            } else {
                StaticAurora()
            }

            // A wash of the chaos colour ties the card to the session.
            Ink.chaos(session.chaosScore)
                .opacity(0.16)
                .blendMode(.plusLighter)
        }
        .frame(width: 360, height: 640)
        .clipped()
    }

    private var header: some View {
        HStack(spacing: 9) {
            Group {
                if let athletePhoto {
                    Image(platform: athletePhoto).resizable().aspectRatio(contentMode: .fill)
                } else {
                    Text(session.user.avatar).font(.system(size: 17))
                }
            }
            .frame(width: 34, height: 34)
            .background(Circle().fill(Ink.voidLift))
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Ink.sweep, lineWidth: 1.4))

            VStack(alignment: .leading, spacing: 0) {
                Text(session.user.displayName)
                    .font(.label(14))
                    .foregroundStyle(Ink.chalk)
                Text(Fmt.dayPart(session.startedAt))
                    .font(.body(10))
                    .foregroundStyle(Ink.mist)
            }

            Spacer()

            Text("DRUNKVA")
                .font(.system(size: 13, weight: .black, design: .rounded))
                .kerning(1.4)
                .foregroundStyle(Ink.sweep)
        }
    }

    private var headline: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Text(session.chaosBand.emoji).font(.system(size: 15))
                Text(session.chaosBand.label.uppercased())
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .kerning(1.8)
                    .foregroundStyle(Ink.chaos(session.chaosScore))
            }

            Text("\(session.vibe) \(session.title)")
                .font(.system(size: 34, weight: .black, design: .rounded))
                .foregroundStyle(Ink.chalk)
                .lineLimit(3)
                .minimumScaleFactor(0.6)
                .shadow(color: Ink.void.opacity(0.8), radius: 8)

            if !session.venues.isEmpty {
                Text(session.venues.prefix(3).joined(separator: "  \u{2192}  "))
                    .font(.body(12))
                    .foregroundStyle(Ink.mist)
                    .lineLimit(2)
            }
        }
    }

    private var stats: some View {
        HStack(spacing: 12) {
            cardStat(Fmt.units(session.totalUnits), "units", Ink.amber)
            cardStat(Fmt.duration(session.durationMinutes), "elapsed", Ink.acid)
            cardStat("\(session.chaosScore)", "chaos", Ink.chaos(session.chaosScore))
        }
        .padding(.vertical, 15)
        .padding(.horizontal, 14)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Ink.void.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Ink.coolGlass, lineWidth: 1)
        )
    }

    private func cardStat(_ value: String, _ label: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.system(size: 22, weight: .black, design: .rounded))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                // scaledToFit inside a definite frame is what actually makes
                // minimumScaleFactor engage; without it the text draws past its column.
                .scaledToFit()
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(label.uppercased())
                .font(.system(size: 8, weight: .heavy, design: .rounded))
                .kerning(1.2)
                .foregroundStyle(Ink.ghost)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var curve: some View {
        // The animated version reveals on appear, which an offscreen render never
        // sees, so the card draws the finished path directly.
        StaticBACWave(curve: session.bacCurve, tint: Ink.chaos(session.chaosScore))
            .frame(height: 74)
    }

    private var footer: some View {
        HStack {
            Text("logged on Drunkva")
                .font(.body(10))
                .foregroundStyle(Ink.ghost)
            Spacer()
            Text("\(session.drinkCount) drinks \u{00B7} \(Fmt.bac(session.peakBac)) peak")
                .font(.body(10))
                .foregroundStyle(Ink.mist)
        }
    }
}

/// Non-animated aurora, for offscreen rendering where TimelineView never ticks.
struct StaticAurora: View {
    var body: some View {
        Canvas { context, size in
            let short = min(size.width, size.height)
            context.addFilter(.blur(radius: short * 0.20))
            context.blendMode = .plusLighter

            let blobs: [(CGPoint, CGFloat, Color)] = [
                (CGPoint(x: size.width * 0.20, y: size.height * 0.18), short * 0.62, Ink.violet),
                (CGPoint(x: size.width * 0.86, y: size.height * 0.30), short * 0.52, Ink.magenta),
                (CGPoint(x: size.width * 0.75, y: size.height * 0.80), short * 0.58, Ink.cyan),
                (CGPoint(x: size.width * 0.15, y: size.height * 0.90), short * 0.44, Ink.acid),
            ]
            for (center, radius, hue) in blobs {
                let rect = CGRect(
                    x: center.x - radius, y: center.y - radius,
                    width: radius * 2, height: radius * 2
                )
                context.fill(
                    Circle().path(in: rect),
                    with: .radialGradient(
                        Gradient(colors: [hue.opacity(0.55), hue.opacity(0)]),
                        center: center, startRadius: 0, endRadius: radius
                    )
                )
            }
        }
    }
}

/// The BAC squiggle with no reveal animation, for the card.
struct StaticBACWave: View {
    var curve: [BACPoint]
    var tint: Color

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let peak = max(curve.map(\.bac).max() ?? 0.02, 0.02)
            let span = max(curve.last?.minute ?? 1, 1)
            let points = curve.map { point in
                CGPoint(
                    x: size.width * CGFloat(point.minute / span),
                    y: 8 + (size.height - 8) * CGFloat(1 - point.bac / peak)
                )
            }

            ZStack {
                if points.count > 1 {
                    path(points, close: size)
                        .fill(
                            LinearGradient(
                                colors: [tint.opacity(0.45), tint.opacity(0.02)],
                                startPoint: .top, endPoint: .bottom
                            )
                        )
                    path(points, close: nil)
                        .stroke(
                            LinearGradient(colors: [Ink.cyan, tint, Ink.violet],
                                           startPoint: .leading, endPoint: .trailing),
                            style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round)
                        )
                }
            }
        }
    }

    private func path(_ points: [CGPoint], close size: CGSize?) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for index in 1..<points.count {
            let previous = points[index - 1]
            let current = points[index]
            let mid = CGPoint(x: (previous.x + current.x) / 2, y: (previous.y + current.y) / 2)
            path.addQuadCurve(to: mid, control: previous)
        }
        if let last = points.last { path.addLine(to: last) }
        if let size {
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.addLine(to: CGPoint(x: 0, y: size.height))
            path.closeSubpath()
        }
        return path
    }
}

// MARK: - Rendering and sharing

enum ShareResult {
    case openedInstagram
    case sharedElsewhere
    case saved(URL)
    case failed(String)
}

@MainActor
enum ShareService {
    /// Renders the card to PNG bytes at story resolution.
    static func render(_ card: ShareCardView) -> Data? {
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3  // 360x640 at 3x -> 1080x1920
        guard let cgImage = renderer.cgImage else { return nil }

        let output = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                output, UTType.png.identifier as CFString, 1, nil
            )
        else { return nil }
        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }

    /// Hands the card to Instagram Stories if it is installed, otherwise falls back
    /// to the normal share sheet.
    ///
    /// Instagram reads the image off the pasteboard after the URL scheme opens it.
    /// `source_application` should be a real Facebook App ID before this ships;
    /// the bundle id is enough to open the composer during development.
    static func shareToInstagram(_ png: Data) -> ShareResult {
        #if canImport(UIKit)
        guard let scheme = URL(string: "instagram-stories://share?source_application=com.drunkva.app"),
              UIApplication.shared.canOpenURL(scheme)
        else {
            return shareSheet(png)
        }

        UIPasteboard.general.setItems(
            [["com.instagram.sharedSticker.backgroundImage": png]],
            options: [.expirationDate: Date().addingTimeInterval(60 * 5)]
        )
        UIApplication.shared.open(scheme)
        return .openedInstagram
        #else
        return save(png)
        #endif
    }

    /// The system share sheet - Messages, AirDrop, Photos, anything installed.
    static func shareSheet(_ png: Data) -> ShareResult {
        #if canImport(UIKit)
        guard let image = UIImage(data: png) else { return .failed("Could not build the image") }
        let controller = UIActivityViewController(activityItems: [image], applicationActivities: nil)

        guard
            let scene = UIApplication.shared.connectedScenes.first(where: {
                $0.activationState == .foregroundActive
            }) as? UIWindowScene,
            let root = scene.keyWindow?.rootViewController
        else { return .failed("No window to present from") }

        // iPad requires an anchor for the popover.
        if let popover = controller.popoverPresentationController {
            popover.sourceView = root.view
            popover.sourceRect = CGRect(
                x: root.view.bounds.midX, y: root.view.bounds.maxY - 40, width: 1, height: 1
            )
            popover.permittedArrowDirections = []
        }
        root.present(controller, animated: true)
        return .sharedElsewhere
        #else
        return save(png)
        #endif
    }

    /// Mac fallback: write it out and reveal it, since you cannot post to a story
    /// from a desktop anyway.
    static func save(_ png: Data) -> ShareResult {
        let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let target = folder.appendingPathComponent("drunkva-\(Int(Date().timeIntervalSince1970)).png")
        do {
            try png.write(to: target)
            #if canImport(AppKit)
            NSWorkspace.shared.activateFileViewerSelecting([target])
            #endif
            return .saved(target)
        } catch {
            return .failed(error.localizedDescription)
        }
    }
}
