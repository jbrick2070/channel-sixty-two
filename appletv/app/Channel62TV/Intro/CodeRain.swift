import SwiftUI

/// Falling light over a page of the app's real source code. The code stands still, so it can be
/// read; the light passes over it. Each demo gets the code that runs it.
struct CodeRain: View {
    let director: IntroDirector
    static let font = UIFont.monospacedSystemFont(ofSize: 22, weight: .medium)
    static let line = 30.0

    var body: some View {
        let page = CodePage.image(for: director.snippet), bright = director.wide ? 1.0 : 0.7, opening = director.demo.id == "handshake"
        TimelineView(.animation(paused: director.calm)) { _ in
            let time = director.calm ? 3 : director.rainTime, opened = director.demoTime
            Canvas { context, size in
                draw(page, at: time, brightness: bright, in: &context, size)
                if opening, !director.calm { melt(at: opened, in: &context, size) }
            }
        }
        .background(Color(red: 0.03, green: 0.04, blue: 0.05))
        .accessibilityHidden(true)
    }

    // intro:begin rain
    private func draw(_ page: Image, at time: Double, brightness: Double, in context: inout GraphicsContext, _ size: CGSize) {
        let whole = CGRect(origin: .zero, size: size), width = 26.4
        context.opacity = 0.13 * brightness
        context.draw(page, in: whole)
        context.opacity = brightness
        context.drawLayer { light in
            for column in 0..<Int(size.width / width) + 1 {
                for drop in 0..<2 {
                    let n = Self.random(column * 7 + drop * 131)
                    let tail = 260 + n * 420, travel = size.height + tail
                    let head = (time * (240 + Self.random(column + drop * 57) * 420) + n * 4000).truncatingRemainder(dividingBy: travel)
                    let strip = CGRect(x: Double(column) * width, y: head - tail, width: width, height: tail)
                    light.fill(Path(strip), with: .linearGradient(
                        Gradient(stops: [.init(color: .clear, location: 0), .init(color: Color(red: 0.05, green: 0.85, blue: 0.35), location: 0.86), .init(color: Color(red: 0.85, green: 1, blue: 0.9), location: 1)]),
                        startPoint: CGPoint(x: 0, y: strip.minY), endPoint: CGPoint(x: 0, y: strip.maxY)))
                }
            }
            light.blendMode = .destinationIn
            light.draw(page, in: whole)
        }
    }
    // intro:end

    /// The test card's colour bars slide away column by column and leave the code behind.
    private func melt(at time: Double, in context: inout GraphicsContext, _ size: CGSize) {
        let bars: [Color] = [.init(white: 0.92), .init(red: 0.92, green: 0.88, blue: 0.12), .init(red: 0.14, green: 0.83, blue: 0.9), .init(red: 0.1, green: 0.85, blue: 0.2), .init(red: 0.88, green: 0.15, blue: 0.88), .init(red: 0.86, green: 0.19, blue: 0.19), .init(red: 0.15, green: 0.2, blue: 0.9)]
        let columns = 70, width = size.width / Double(columns)
        for c in 0..<columns {
            let late = max(0, time - 0.45 - Self.random(c * 3 + 5) * 0.8)
            let y = late * late * 1500
            guard y < size.height else { continue }
            context.fill(Path(CGRect(x: Double(c) * width, y: y, width: width + 1, height: size.height - y)), with: .color(bars[c * bars.count / columns]))
        }
    }

    static func random(_ n: Int) -> Double {
        let x = sin(Double(n) * 12.9898) * 43758.5453
        return x - x.rounded(.down)
    }
}

/// One screen full of code, drawn once and reused for every frame. Each one takes 8 MB, so only the last two stay.
@MainActor
enum CodePage {
    private static var made: [String: Image] = [:]
    private static var order: [String] = []

    static func forget() { made = [:]; order = [] }

    static func image(for snippet: String) -> Image {
        if let image = made[snippet] { return image }
        let own = Snippets.shared.lines(snippet), code = own.isEmpty ? Snippets.shared.everything : own
        let size = CGSize(width: 1920, height: 1080), attributes: [NSAttributedString.Key: Any] = [.font: CodeRain.font, .foregroundColor: UIColor.white]
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let lines = code.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let picture = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            guard !lines.isEmpty else { return }
            for row in 0..<36 {
                // Each row runs on through the code, starting one line further than the row above.
                var text = "", next = row
                while text.count < 150 { text += lines[next % lines.count] + "   "; next += max(1, lines.count / 3) }
                (text as NSString).draw(at: CGPoint(x: -Double(row * 37 % 90), y: Double(row) * CodeRain.line), withAttributes: attributes)
            }
        }
        let image = Image(uiImage: picture)
        made[snippet] = image
        order.append(snippet)
        if order.count > 2 { made[order.removeFirst()] = nil }
        return image
    }
}
