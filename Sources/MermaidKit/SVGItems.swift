import CoreGraphics

extension MermaidSVG {
    // The parser keeps an immutable copy, never the CGMutablePath that built it.
    struct Path: @unchecked Sendable {
        let geometry: CGPath
        let fill: CGColor?
        let stroke: CGColor?
        let lineWidth: CGFloat
        let lineCap: CGLineCap
        let lineJoin: CGLineJoin

        init?(_ attributes: [String: String]) {
            guard attributes.keys.allSatisfy({
                ["d", "fill", "stroke", "stroke-width", "stroke-linecap", "stroke-linejoin"].contains($0)
            }), let geometry = attributes["d"].flatMap(Self.makePath),
                let fill = Paint(attributes["fill", default: "#000000"]),
                let stroke = Paint(attributes["stroke", default: "none"]),
                let lineWidth = SVGNumbers.scalar(attributes["stroke-width", default: "1"]), lineWidth >= 0 else {
                return nil
            }
            switch attributes["stroke-linecap", default: "butt"] {
            case "butt": lineCap = .butt
            case "round": lineCap = .round
            case "square": lineCap = .square
            default: return nil
            }
            switch attributes["stroke-linejoin", default: "miter"] {
            case "miter": lineJoin = .miter
            case "round": lineJoin = .round
            case "bevel": lineJoin = .bevel
            default: return nil
            }
            self.geometry = geometry
            self.fill = fill.color
            self.stroke = stroke.color
            self.lineWidth = lineWidth
        }

        private static func makePath(_ value: String) -> CGPath? {
            var scanner = SVGNumbers(value)
            scanner.skipSpace()
            guard scanner.next == 77 else { return nil }  // M starts a path.
            let path = CGMutablePath()
            while scanner.next != nil {
                if scanner.take(90) {  // Z
                    path.closeSubpath()
                    scanner.skipSpace()
                    continue
                }
                var move = scanner.take(77)  // M
                guard move || scanner.take(76) else { return nil }  // L
                scanner.skipSpace()
                repeat {
                    guard let x = scanner.number() else { return nil }
                    // A sign or the start of the next decimal can delimit path numbers without whitespace.
                    scanner.separator()
                    guard let y = scanner.number() else { return nil }
                    let point = CGPoint(x: x, y: y)
                    if move {
                        path.move(to: point)
                        move = false  // Additional coordinate pairs following M are lines.
                    } else {
                        path.addLine(to: point)
                    }
                    scanner.skipSpace()
                    if scanner.take(44) {
                        scanner.skipSpace()
                        guard scanner.startsNumber else { return nil }
                    }
                } while scanner.startsNumber
            }
            return path.copy()
        }
    }

    struct Text: Sendable {
        enum Anchor: String, Sendable {
            case start, middle, end
        }

        struct Style: Sendable {
            let fill: CGColor?
            let fontSize: CGFloat
            let weight: Int
            let anchor: Anchor

            init?(_ attributes: [String: String]) {
                guard attributes.keys.allSatisfy({
                    ["x", "y", "fill", "fill-opacity", "font-family", "font-size", "font-weight", "text-anchor"].contains($0)
                }), let fontSize = attributes["font-size"].flatMap(SVGNumbers.scalar), fontSize > 0,
                    let alpha = SVGNumbers.scalar(attributes["fill-opacity", default: "1"]), (0...1).contains(alpha),
                    let paint = Paint(attributes["fill", default: "#000000"], alpha: alpha),
                    let anchor = Anchor(rawValue: attributes["text-anchor", default: "start"]) else { return nil }
                let fontWeight = attributes["font-weight", default: "normal"]
                switch fontWeight {
                case "normal": weight = 400
                case "bold": weight = 700
                default:
                    guard fontWeight.utf8.count == 3, fontWeight.utf8.allSatisfy({ (48...57).contains($0) }),
                          let weight = Int(fontWeight), (100...900).contains(weight) else { return nil }
                    self.weight = weight
                }
                self.fontSize = fontSize
                fill = paint.color
                self.anchor = anchor
            }
        }

        let position: CGPoint
        let style: Style
        var value = ""
    }
}

private struct Paint {
    let color: CGColor?

    init?(_ value: String, alpha: CGFloat = 1) {
        if value == "none" {
            color = nil
            return
        }
        let digits = value.utf8.dropFirst()
        guard value.utf8.first == 35, digits.count == 6,
              digits.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }),
              let rgb = UInt32(String(decoding: digits, as: UTF8.self), radix: 16) else { return nil }
        color = CGColor(
            srgbRed: CGFloat(rgb >> 16) / 255,
            green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255,
            alpha: alpha
        )
    }
}
