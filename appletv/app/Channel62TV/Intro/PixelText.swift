import SwiftUI

/// ½'s voice: any script, drawn small without smoothing and blown up into fat pixels.
struct PixelText: View {
    let text: String
    var pixel: CGFloat = 4
    var size: CGFloat = 15
    var maxWidth: CGFloat = 900
    let time: Double

    var body: some View {
        if let dots = Dots.make(text, size: size, maxWidth: maxWidth / pixel) {
            let width = CGFloat(dots.width) * pixel, height = CGFloat(dots.height) * pixel
            let shape = Image(decorative: dots, scale: 1).interpolation(.none).resizable()
            ZStack {
                shape.colorMultiply(.black).offset(x: pixel, y: pixel)
                shape.colorMultiply(.black).offset(x: -pixel / 2, y: 0)
                CopperBars(time: time).mask(shape)
            }
            .frame(width: width, height: height)
            .accessibilityLabel(text)
        }
    }
}

/// Moving bands of colour, as on an Amiga.
private struct CopperBars: View {
    let time: Double
    private static let colors: [Color] = [.init(red: 1, green: 0.9, blue: 0.2), .init(red: 1, green: 0.55, blue: 0.15), .init(red: 1, green: 0.35, blue: 0.75), .init(red: 0.4, green: 0.9, blue: 1), .init(red: 1, green: 0.9, blue: 0.2)]

    var body: some View {
        GeometryReader { box in
            let height = box.size.height * 2, shift = (time * 60).truncatingRemainder(dividingBy: height)
            LinearGradient(colors: Self.colors + Self.colors.dropFirst() + Self.colors.dropFirst(), startPoint: .top, endPoint: .bottom)
                .frame(height: height * 3)
                .offset(y: -shift - height * 0.5)
        }
        .clipped()
    }
}

@MainActor
private enum Dots {
    private static var made: [String: CGImage] = [:]

    static func make(_ text: String, size: CGFloat, maxWidth: CGFloat) -> CGImage? {
        let key = "\(text)|\(size)|\(maxWidth)"
        if let image = made[key] { return image }
        let style = NSMutableParagraphStyle()
        style.alignment = .right
        style.lineHeightMultiple = 0.86
        let string = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: size, weight: .heavy), .foregroundColor: UIColor.white, .kern: 0.6, .paragraphStyle: style])
        let box = string.boundingRect(with: CGSize(width: maxWidth, height: 200), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        let width = Int(ceil(box.width)) + 4, height = Int(ceil(box.height)) + 4
        guard width > 4, let bitmap = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        bitmap.translateBy(x: 0, y: CGFloat(height))
        bitmap.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(bitmap)
        string.draw(with: CGRect(x: 2, y: 2, width: CGFloat(width - 4) + 1, height: CGFloat(height)), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        UIGraphicsPopContext()
        // No smooth edges: a dot is on or off.
        if let data = bitmap.data?.bindMemory(to: UInt8.self, capacity: width * height * 4) {
            for i in 0..<width * height {
                let on: UInt8 = data[i * 4 + 3] > 105 ? 255 : 0
                for c in 0..<4 { data[i * 4 + c] = on }
            }
        }
        let image = bitmap.makeImage()
        made[key] = image
        return image
    }
}
