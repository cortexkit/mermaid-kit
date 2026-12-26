import CoreGraphics
import CoreText
import Foundation

/// A Mermaid diagram that can be measured and drawn without a web view.
public struct MermaidDiagram: Sendable {
    private let svg: MermaidSVG

    // The SVG reader is for our layout engine's output, not arbitrary attachments.
    init?(svg: Data) {
        guard let parsed = MermaidSVG(svg) else { return nil }
        self.svg = parsed
    }

    public var size: CGSize { svg.size }

    public var accessibilityLabels: [String] {
        svg.items.compactMap { item in
            guard case .text(let text) = item.content else { return nil }
            return text.value
        }
    }

    /// Draws into a y-up Core Graphics context at the current origin, leaving the background transparent.
    public func draw(in context: CGContext) {
        let previousPath = context.path
        let previousTextMatrix = context.textMatrix
        let previousTextPosition = context.textPosition
        context.saveGState()
        defer {
            context.restoreGState()
            context.beginPath()
            if let previousPath { context.addPath(previousPath) }
            context.textMatrix = previousTextMatrix
            context.textPosition = previousTextPosition
        }

        context.clip(to: CGRect(origin: .zero, size: size))
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        for item in svg.items {
            context.saveGState()
            context.concatenate(item.transform)
            switch item.content {
            case .path(let path): path.draw(in: context)
            case .text(let text): text.draw(in: context)
            }
            context.restoreGState()
        }
    }
}

private extension MermaidSVG.Path {
    func draw(in context: CGContext) {
        // A zero-width SVG stroke is invisible, not a Core Graphics hairline.
        let stroke = lineWidth > 0 ? stroke : nil
        guard fill != nil || stroke != nil else { return }
        context.beginPath()
        context.addPath(geometry)
        if let fill { context.setFillColor(fill) }
        if let stroke {
            context.setStrokeColor(stroke)
            context.setLineWidth(lineWidth)
            context.setLineCap(lineCap)
            context.setLineJoin(lineJoin)
            context.setMiterLimit(4)
            context.setLineDash(phase: 0, lengths: [])
        }
        context.drawPath(using: stroke == nil ? .fill : (fill == nil ? .stroke : .fillStroke))
    }
}

private extension MermaidSVG.Text {
    func draw(in context: CGContext) {
        guard let fill = style.fill, fill.alpha > 0, !value.isEmpty else { return }
        let attributes = [kCTFontAttributeName: style.systemFont, kCTForegroundColorAttributeName: fill] as CFDictionary
        let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, value as CFString, attributes))
        let advance = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        let offset: CGFloat
        switch style.anchor {
        case .start: offset = 0
        case .middle: offset = advance / 2
        case .end: offset = advance
        }

        // Keep the SVG baseline, but reverse the SVG y-axis for Core Text's upright glyphs.
        context.translateBy(x: position.x - offset, y: position.y)
        context.scaleBy(x: 1, y: -1)
        context.textMatrix = .identity
        context.textPosition = .zero
        context.setTextDrawingMode(.fill)
        CTLineDraw(line, context)
    }
}

private extension MermaidSVG.Text.Style {
    var systemFont: CTFont {
        let font = CTFontCreateUIFontForLanguage(.system, fontSize, nil) ?? CTFontCreateWithName("Helvetica" as CFString, fontSize, nil)
        if weight == 400 { return font }

        // Core Text uses normalized traits, not CSS units. Interpolate between the system face weights.
        let traits = [-0.8, -0.6, -0.4, 0, 0.23, 0.30, 0.40, 0.56, 0.62, 0.62]
        let index = weight / 100 - 1
        let fraction = Double(weight % 100) / 100
        let trait = traits[index] + fraction * (traits[index + 1] - traits[index])
        let attributes = [kCTFontTraitsAttribute: [kCTFontWeightTrait: trait]] as CFDictionary
        let descriptor = CTFontDescriptorCreateWithAttributes(attributes)
        return CTFontCreateCopyWithAttributes(font, 0, nil, descriptor)
    }
}
