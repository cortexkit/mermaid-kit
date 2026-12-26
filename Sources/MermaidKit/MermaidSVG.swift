import CoreGraphics
import Foundation

struct MermaidSVG: Sendable {
    struct Item: Sendable {
        enum Content: Sendable {
            case path(Path)
            case text(Text)
        }

        let transform: CGAffineTransform
        let content: Content
    }

    let size: CGSize
    let items: [Item]

    init?(_ data: Data) {
        // Check the encoding and exclude declarations before XMLParser can process a DTD.
        // The renderer emits UTF-8 elements only, with no comments, CDATA or instructions.
        guard data.count <= 2 * 1024 * 1024, !data.contains(0),
              let source = String(data: data, encoding: .utf8),
              !zip(source.utf8, source.utf8.dropFirst()).contains(where: { first, second in
                  first == 60 && (second == 33 || second == 63)  // <! or <?
              }) else { return nil }

        let delegate = Reader()
        let parser = XMLParser(data: data)
        parser.externalEntityResolvingPolicy = .never
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse(), !delegate.failed, delegate.stack.isEmpty,
              let size = delegate.size else { return nil }
        self.size = size
        items = delegate.items
    }
}

private final class Reader: NSObject, XMLParserDelegate {
    enum Element {
        case svg, group, path, text, span
    }

    struct Frame {
        let element: Element
        let transform: CGAffineTransform
    }

    private struct MultilineText {
        let style: MermaidSVG.Text.Style
        var hasSpan = false
    }

    var failed = false
    var stack: [Frame] = []
    var size: CGSize?
    var items: [MermaidSVG.Item] = []
    private var pathCount = 0
    private var textCount = 0
    private var text: MermaidSVG.Text?
    private var multilineText: MultilineText?

    private func refuse(_ parser: XMLParser) {
        failed = true
        parser.abortParsing()
    }

    func parser(_ parser: XMLParser, parseErrorOccurred parseError: any Error) {
        failed = true
    }

    func parser(
        _ parser: XMLParser, didStartElement elementName: String,
        namespaceURI: String?, qualifiedName: String?, attributes: [String: String]
    ) {
        guard !failed else { return }
        guard let parent = stack.last else {
            guard size == nil, elementName == "svg", let rootSize = Self.rootSize(attributes) else {
                return refuse(parser)
            }
            size = rootSize
            stack.append(Frame(element: .svg, transform: .identity))
            return
        }

        if parent.element == .text {
            // The renderer gives each wrapped line an absolute x and baseline, with no style overrides.
            guard elementName == "tspan", let multilineText, textCount < 400, attributes.count == 2,
                  let x = attributes["x"].flatMap(SVGNumbers.scalar),
                  let y = attributes["y"].flatMap(SVGNumbers.scalar) else { return refuse(parser) }
            textCount += 1
            self.multilineText?.hasSpan = true
            text = .init(position: CGPoint(x: x, y: y), style: multilineText.style)
            stack.append(Frame(element: .span, transform: parent.transform))
            return
        }

        guard parent.element == .svg || parent.element == .group else { return refuse(parser) }
        switch elementName {
        case "g":
            guard let group = Self.groupTransform(attributes) else { return refuse(parser) }
            // Store the inherited transform so a leaf can be drawn without traversing the groups again.
            let transform = group.concatenating(parent.transform)
            guard transform.a > 0, transform.tx.isFinite, transform.ty.isFinite else { return refuse(parser) }
            stack.append(Frame(element: .group, transform: transform))
        case "path":
            guard pathCount < 400, let path = MermaidSVG.Path(attributes) else { return refuse(parser) }
            pathCount += 1
            items.append(.init(transform: parent.transform, content: .path(path)))
            stack.append(Frame(element: .path, transform: parent.transform))
        case "text":
            guard textCount < 400, let style = MermaidSVG.Text.Style(attributes),
                  let x = attributes["x"].flatMap(SVGNumbers.scalar) else { return refuse(parser) }
            textCount += 1
            if let baseline = attributes["y"] {
                guard let y = SVGNumbers.scalar(baseline) else { return refuse(parser) }
                text = .init(position: CGPoint(x: x, y: y), style: style)
            } else {
                // Only containers for positioned tspan lines omit the parent baseline.
                multilineText = MultilineText(style: style)
            }
            stack.append(Frame(element: .text, transform: parent.transform))
        default:
            refuse(parser)
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard !failed else { return }
        if text != nil {
            text?.value += string
        } else if !string.utf8.allSatisfy(SVGNumbers.isSpace) {
            refuse(parser)
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        guard !failed, let frame = stack.popLast() else { return }
        if frame.element == .text, let multilineText {
            guard multilineText.hasSpan else { return refuse(parser) }
            self.multilineText = nil
        } else if (frame.element == .text || frame.element == .span), let text {
            items.append(.init(transform: frame.transform, content: .text(text)))
            self.text = nil
        }
    }

    private static func rootSize(_ attributes: [String: String]) -> CGSize? {
        guard attributes.keys.allSatisfy({ ["width", "height", "viewBox", "xmlns"].contains($0) }),
              attributes["xmlns", default: "http://www.w3.org/2000/svg"] == "http://www.w3.org/2000/svg",
              let width = attributes["width"].flatMap(SVGNumbers.scalar), (0 < width && width <= 4096),
              let height = attributes["height"].flatMap(SVGNumbers.scalar), (0 < height && height <= 4096),
              let viewBox = attributes["viewBox"].flatMap({ SVGNumbers.list($0, count: 4) }),
              viewBox == [0, 0, width, height] else { return nil }
        return CGSize(width: width, height: height)
    }

    private static func groupTransform(_ attributes: [String: String]) -> CGAffineTransform? {
        if attributes.isEmpty { return .identity }
        guard attributes.count == 1, let value = attributes["transform"], value.last == ")" else { return nil }

        if value.hasPrefix("translate("),
           let pair = SVGNumbers.list(String(value.dropFirst(10).dropLast()), count: 2) {
            return CGAffineTransform(translationX: pair[0], y: pair[1])
        }
        if value.hasPrefix("scale("),
           let factor = SVGNumbers.scalar(String(value.dropFirst(6).dropLast())), factor > 0, factor <= 1 {
            return CGAffineTransform(scaleX: factor, y: factor)
        }
        return nil
    }
}
