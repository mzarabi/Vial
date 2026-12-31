import AppKit

/// Everything the menu bar item shows, as plain values. Readings that aren't shown stay nil, so
/// they don't cause redraws.
struct MenuBarState: Equatable {
    var cpuLevel: Double
    /// How full the memory tube is.
    var memoryLevel: Double
    var attention: Attention?
    var palette = AlertPalette.standard
    var style = MenuBarStyle.tubes
    var cpu: String?
    var memory: String?
    var temperature: String?
    var download: String?
    var upload: String?
}

extension MenuBarState {
    init(store: MetricsStore) {
        cpuLevel = TubeLevel.fill(for: store.smoothedCPU ?? 0)
        memoryLevel = TubeLevel.tube(for: store.memory?.fraction ?? 0)
        attention = store.attention
        palette = store.alertPalette
        style = store.menuBarStyle
        if style.showsPercent {
            cpu = store.smoothedCPU.map(Format.percent) ?? "–"
            memory = store.memory.map { Format.percent($0.fraction) } ?? "–"
        }
        if store.menuBarTemperature {
            temperature = store.temperature.map { Format.degrees($0.average) } ?? "–"
        }
        if store.menuBarNetwork {
            let unit = store.networkUnit
            download = store.smoothedDown.map { Format.compactRate($0, unit: unit) } ?? "–"
            upload = store.smoothedUp.map { Format.compactRate($0, unit: unit) } ?? "–"
        }
    }
}

/// Draws the menu bar item with AppKit: CPU and memory as two tubes with liquid inside, as
/// numbers, or both, then any extra readings. Calm, it's a template image, drawn in black, so
/// macOS tints it like every other menu bar icon. In an alert the reading that needs attention
/// changes color and says nothing else. (SwiftUI's ImageRenderer would be simpler but costs a GPU
/// render pass for every update.)
enum MenuBarImage {
    static let height: CGFloat = 18
    static let tubeSize = CGSize(width: 10, height: 17)
    static let tubeGap: CGFloat = 4
    /// Between CPU and memory when each has its number beside or above it.
    private static let pairGap: CGFloat = 6
    /// Before each extra reading.
    private static let extraGap: CGFloat = 5

    private static let large = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    private static let medium = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .medium)
    private static let small = NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .medium)
    private static let caption = NSFont.systemFont(ofSize: 7, weight: .semibold)

    /// One piece of the item, `gap` points after the one before it.
    private struct Piece {
        var gap: CGFloat = 0
        var width: CGFloat
        var draw: (_ x: CGFloat) -> Void
    }

    /// `motion` is where the tubes are mid-animation. Without it they're drawn at rest.
    static func image(for state: MenuBarState, motion: TubeMotion? = nil) -> NSImage {
        let pieces = pieces(for: state, motion: motion ?? TubeMotion(cpu: state.cpuLevel, memory: state.memoryLevel))
        let width = pieces.reduce(0) { $0 + $1.gap + $1.width }
        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            var x: CGFloat = 0
            for piece in pieces {
                x += piece.gap
                piece.draw(x)
                x += piece.width
            }
            return true
        }
        image.isTemplate = state.attention == nil
        return image
    }

    /// Percentages and degrees get room for two digits, so the item holds still as they change
    /// and only widens for the rare third one, rather than always leaving a hole for it.
    private static func pieces(for state: MenuBarState, motion: TubeMotion) -> [Piece] {
        // Attention is drawn in color, so it can't be a template image. The system colors
        // resolve against the menu bar's own appearance when the image is drawn.
        let alert: NSColor = switch state.attention?.severity {
        case nil: .black
        case .warning: state.palette.warningNS
        case .critical: state.palette.criticalNS
        }
        // Only the reading that needs attention changes color: CPU, memory, or for heat both
        // and the temperature. The rest stays in the menu bar's usual color.
        let calm: NSColor = state.attention == nil ? .black : .labelColor
        let reason = state.attention?.reason
        let cpuColor = reason == .cpu || reason == .thermal ? alert : calm
        let memoryColor = reason == .memory || reason == .thermal ? alert : calm
        let cpu = state.cpu ?? "–"
        let memory = state.memory ?? "–"

        var pieces: [Piece]
        switch state.style {
        case .tubes:
            pieces = [tube(motion.cpu, motion.wobble, cpuColor),
                      tube(motion.memory, motion.wobble, memoryColor, gap: tubeGap)]
        case .tubesPercent:
            pieces = [tube(motion.cpu, motion.wobble, cpuColor),
                      line(cpu, color: cpuColor, width: slot(cpu, "00%", large), gap: 3),
                      tube(motion.memory, motion.wobble, memoryColor, gap: pairGap),
                      line(memory, color: memoryColor, width: slot(memory, "00%", large), gap: 3)]
        case .tubesStacked:
            let width = max(slot(cpu, "00%", small), slot(memory, "00%", small))
            pieces = [tube(motion.cpu, motion.wobble, cpuColor),
                      tube(motion.memory, motion.wobble, memoryColor, gap: tubeGap),
                      Piece(gap: 3, width: width) { x in
                          let right = x + width
                          text(cpu, small, cpuColor, right: right, baseline: 10)
                          text(memory, small, memoryColor, right: right, baseline: 1.5)
                      }]
        case .numbers:
            pieces = [labelled("CPU", cpu, color: cpuColor),
                      labelled("MEM", memory, color: memoryColor, gap: pairGap)]
        }

        if let temperature = state.temperature {
            pieces.append(line(temperature, color: reason == .thermal ? alert : calm,
                               width: slot(temperature, "00°", large), gap: extraGap))
        }
        if let download = state.download, let upload = state.upload {
            let arrow = textWidth("↑", small)
            let width = arrow + 2 + textWidth("999M", small)
            pieces.append(Piece(gap: extraGap, width: width) { x in
                for (symbol, value, baseline) in [("↑", upload, 10.0), ("↓", download, 1.5)] {
                    text(symbol, small, calm.withAlphaComponent(0.65), x: x, baseline: baseline)
                    text(value, small, calm, right: x + width, baseline: baseline)
                }
            })
        }
        return pieces
    }

    private static func line(_ string: String, color: NSColor, width: CGFloat, gap: CGFloat) -> Piece {
        Piece(gap: gap, width: width) { x in
            text(string, large, color, x: x, baseline: 4.5)
        }
    }

    /// A small caption over its number, both centered.
    private static func labelled(_ label: String, _ value: String, color: NSColor, gap: CGFloat = 0) -> Piece {
        let width = max(textWidth(label, caption), slot(value, "00%", medium))
        return Piece(gap: gap, width: width) { x in
            text(label, caption, color.withAlphaComponent(0.65),
                 x: x + (width - textWidth(label, caption)) / 2, baseline: 11.5)
            text(value, medium, color, x: x + (width - textWidth(value, medium)) / 2, baseline: 1.5)
        }
    }

    /// The width of `value`, but never less than that of `usual`.
    private static func slot(_ value: String, _ usual: String, _ font: NSFont) -> CGFloat {
        max(textWidth(value, font), textWidth(usual, font))
    }

    private static func textWidth(_ string: String, _ font: NSFont) -> CGFloat {
        ceil((string as NSString).size(withAttributes: [.font: font]).width)
    }

    private static func text(_ string: String, _ font: NSFont, _ color: NSColor, x: CGFloat, baseline: CGFloat) {
        (string as NSString).draw(at: CGPoint(x: x, y: baseline + font.descender),
                                  withAttributes: [.font: font, .foregroundColor: color])
    }

    private static func text(_ string: String, _ font: NSFont, _ color: NSColor, right: CGFloat, baseline: CGFloat) {
        text(string, font, color, x: right - textWidth(string, font), baseline: baseline)
    }

    /// A capsule with liquid inside.
    private static func tube(_ level: Double, _ wobble: Double, _ color: NSColor, gap: CGFloat = 0) -> Piece {
        Piece(gap: gap, width: tubeSize.width) { x in
            let rect = CGRect(x: x, y: (height - tubeSize.height) / 2, width: tubeSize.width, height: tubeSize.height)
            color.set()
            let lineWidth: CGFloat = 1.5
            let outline = rect.insetBy(dx: lineWidth / 2, dy: lineWidth / 2)
            let ring = NSBezierPath(roundedRect: outline, xRadius: outline.width / 2, yRadius: outline.width / 2)
            ring.lineWidth = lineWidth
            ring.stroke()

            let inner = rect.insetBy(dx: 2.4, dy: 2.4)
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: inner, xRadius: inner.width / 2, yRadius: inner.width / 2).addClip()
            fillLiquid(in: inner, level: level, wobble: wobble)
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    /// Liquid up to `level` of `inner`'s height with a gentle wave on top. The caller clips it.
    private static func fillLiquid(in inner: CGRect, level: Double, wobble: Double = 1) {
        let level = min(max(level, 0), 1)
        let top = inner.minY + inner.height * level
        let amplitude = level >= 1 ? 0 : inner.height * 0.08 * wobble
        let liquid = NSBezierPath()
        liquid.move(to: CGPoint(x: inner.minX, y: top))
        liquid.curve(to: CGPoint(x: inner.midX, y: top),
                     controlPoint: CGPoint(x: inner.minX + inner.width / 4, y: top + amplitude))
        liquid.curve(to: CGPoint(x: inner.maxX, y: top),
                     controlPoint: CGPoint(x: inner.maxX - inner.width / 4, y: top - amplitude))
        liquid.line(to: CGPoint(x: inner.maxX, y: inner.minY))
        liquid.line(to: CGPoint(x: inner.minX, y: inner.minY))
        liquid.close()
        liquid.fill()
    }
}
