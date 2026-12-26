import CoreGraphics
import Foundation
import Testing
@testable import MermaidKit

private struct Fixture: Sendable, CustomTestStringConvertible {
    let name: String
    let paths: Int
    let texts: Int
    let size: CGSize
    let group: CGAffineTransform
    let rootTexts: Int

    var testDescription: String { name }

    init(_ name: String, _ paths: Int, _ texts: Int, _ width: CGFloat, _ height: CGFloat,
         scale: CGFloat = 1, translateY: CGFloat = 0, rootTexts: Int = 0) {
        self.name = name
        self.paths = paths
        self.texts = texts
        size = CGSize(width: width, height: height)
        group = CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: 0, ty: translateY)
        self.rootTexts = rootTexts
    }

    static let all: [Self] = [
        .init("preview-handoff-dark", 58, 10, 314, 227.65, scale: 0.92),
        .init("preview-handoff-light", 58, 10, 314, 227.65, scale: 0.92),
        .init("preview-release-dark", 24, 7, 314, 361.27, scale: 0.96),
        .init("preview-release-light", 24, 7, 314, 361.27, scale: 0.96),
        .init("preview-time-dark", 9, 7, 303.73, 234.99, translateY: 32, rootTexts: 1),
        .init("preview-time-light", 9, 7, 303.73, 234.99, translateY: 32, rootTexts: 1),
        .init("probe-flow", 16, 5, 314, 42.64, scale: 0.78),
        .init("probe-pie", 9, 7, 295.95, 234.97, translateY: 32, rootTexts: 1),
        .init("probe-sequence", 26, 6, 171, 171),
        .init("probe-unicode", 6, 2, 115.63, 119),
        .init("phone-break", 2, 2, 101.58, 55),
        .init("phone-edge-label", 8, 3, 237.98, 39),
        .init("phone-flow", 24, 12, 471.39, 284.75, scale: 0.75),
        .init("phone-note", 7, 3, 75, 141),
        .init("phone-self-message", 7, 3, 134.38, 151),
        .init("phone-sequence", 57, 16, 515.42, 323.75, scale: 0.75),
    ]
}

func fixtureData(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "svg", subdirectory: "trial"))
    return try Data(contentsOf: url)
}

@Test(arguments: Fixture.all)
private func parsesMeasuredFixture(_ fixture: Fixture) throws {
    let bytes = try fixtureData(fixture.name)
    let svg = try #require(MermaidSVG(bytes))
    let diagram = try #require(MermaidDiagram(svg: bytes))
    let paths = svg.items.filter { if case .path = $0.content { true } else { false } }
    let texts = svg.items.filter { if case .text = $0.content { true } else { false } }
    #expect(paths.count == fixture.paths)
    #expect(texts.count == fixture.texts)
    #expect(diagram.size == fixture.size)
    #expect(diagram.accessibilityLabels.count == fixture.texts)
    #expect(paths.allSatisfy { $0.transform == fixture.group })
    #expect(texts.prefix(fixture.rootTexts).allSatisfy { $0.transform == .identity })
    #expect(texts.dropFirst(fixture.rootTexts).allSatisfy { $0.transform == fixture.group })
}

@Test private func decodesLabelsInDocumentOrder() throws {
    let diagram = try #require(MermaidDiagram(svg: fixtureData("probe-unicode")))
    #expect(diagram.accessibilityLabels == ["España & 東京", "İstanbul"])
    let pie = try #require(MermaidDiagram(svg: fixtureData("probe-pie")))
    #expect(pie.accessibilityLabels == ["Time", "32%", "54%", "14%", "Design", "Build", "Test"])
}

@Test private func phoneLabelLinesUseRendererBaselines() throws {
    try expectLines("phone-break", [
        (0, "First line", 50.79, 22.5),
        (1, "Second line", 50.79, 40.5),
    ])
    try expectLines("phone-flow", [
        (2, "checked with the ", 430.58, 252.83),
        (3, "listed key for that job", 430.58, 268.83),
        (4, "Private root key", 88.51, 22.83),
        (5, "Cryptomator on iCloud", 88.51, 40.83),
        (6, "List of public keys", 88.51, 140.83),
        (7, "and their permitted jobs", 88.51, 158.83),
        (9, "Root public key", 297.08, 140.83),
        (10, "included in the program", 297.08, 158.83),
    ])
    try expectLines("phone-sequence", [
        (0, "Signed list 2 permits the new ", 177.33, 67.83),
        (1, "model key", 177.33, 83.83),
        (4, "Check list 2 with the root public ", 502.87, 197.83),
        (5, "key", 502.87, 213.83),
        (6, "Check the update with the listed ", 502.87, 269.83),
        (7, "model key", 502.87, 285.83),
        (8, "A model key cannot authorize a ", 494.87, 350.83),
        (9, "software upgrade", 494.87, 366.83),
    ])
}

private func expectLines(_ name: String, _ expected: [(index: Int, label: String, x: CGFloat, y: CGFloat)]) throws {
    let svg = try #require(MermaidSVG(fixtureData(name)))
    let lines = svg.items.compactMap { item -> MermaidSVG.Text? in
        guard case .text(let line) = item.content else { return nil }
        return line
    }
    for (index, label, x, y) in expected {
        try #require(lines.indices.contains(index))
        #expect(lines[index].value == label)
        #expect(lines[index].position == CGPoint(x: x, y: y))
    }
}

@Test private func spansInheritTheirParentStyleButUseTheirOwnCoordinates() throws {
    let bytes = try fixtureData("phone-break")
    let source = try #require(String(data: bytes, encoding: .utf8))
    let edited = source.replacingOccurrences(of: "font-size=\"13\"", with: "font-size=\"13\" font-weight=\"bold\" fill-opacity=\"0.5\"")
        .replacingOccurrences(of: #"<tspan x="50.79" y="40.5""#, with: #"<tspan x="52" y="40.5""#)
    let svg = try #require(MermaidSVG(Data(edited.utf8)))
    let last = try #require(svg.items.last)
    guard case .text(let line) = last.content else {
        Issue.record("Expected the second line")
        return
    }
    #expect(line.value == "Second line")
    #expect(line.position == CGPoint(x: 52, y: 40.5))
    #expect(line.style.anchor == .middle)
    #expect(line.style.fontSize == 13)
    #expect(line.style.weight == 700)
    let fill = try #require(line.style.fill)
    #expect(fill == CGColor(srgbRed: 26.0 / 255, green: 28.0 / 255, blue: 31.0 / 255, alpha: 0.5))
}

@Test(arguments: Fixture.all)
private func rasterizesMeasuredFixtureAt2x(_ fixture: Fixture) throws {
    let diagram = try #require(MermaidDiagram(svg: fixtureData(fixture.name)))
    let bitmap = try Bitmap(diagram)
    #expect(bitmap.width == Int(ceil(fixture.size.width * 2)))
    #expect(bitmap.height == Int(ceil(fixture.size.height * 2)))
    #expect(bitmap.hasVisiblePixels)
}

private struct TextSample: Sendable, CustomTestStringConvertible {
    let name: String
    let ink: CGRect
    let background: CGPoint

    var testDescription: String { name }

    static let dark: [Self] = [
        .init(name: "preview-handoff-dark", ink: CGRect(x: 23, y: 11, width: 23, height: 10),
              background: CGPoint(x: 10, y: 17)),  // Phone, inside the scaled box.
        .init(name: "preview-release-dark", ink: CGRect(x: 179, y: 12, width: 24, height: 11),
              background: CGPoint(x: 192, y: 29)),  // Fonso finishes the change, inside the scaled box.
        .init(name: "preview-time-dark", ink: CGRect(x: 255, y: 105, width: 24, height: 9),
              background: CGPoint(x: 253, y: 116)),  // Design, in the translated legend.
    ]
}

@Test(arguments: TextSample.dark)
private func paintsLightTextOverDark(_ sample: TextSample) throws {
    let diagram = try #require(MermaidDiagram(svg: fixtureData(sample.name)))
    let bitmap = try Bitmap(diagram, darkBackground: true)
    // Sample a glyph's expected ink region rather than a single pixel that could land between letters.
    #expect(bitmap.countPixels(in: sample.ink) { $0 > 210 } >= 5)
    #expect(bitmap.brightness(atX: Int(sample.background.x * 2), y: Int(sample.background.y * 2)) < 45)
}

@Test private func drawsUntransformedLabelInItsBox() throws {
    let diagram = try #require(MermaidDiagram(svg: fixtureData("probe-unicode")))
    let bitmap = try Bitmap(diagram)
    #expect(bitmap.countPixels(in: CGRect(x: 36, y: 13, width: 43, height: 11)) { $0 < 75 } >= 5)
    #expect(bitmap.brightness(atX: 20, y: 35) > 245)
}

@Test private func drawsBothLinesInsideTheNode() throws {
    let diagram = try #require(MermaidDiagram(svg: fixtureData("phone-break")))
    let bitmap = try Bitmap(diagram)
    #expect(bitmap.countPixels(in: CGRect(x: 17, y: 11, width: 68, height: 13)) { $0 < 75 } >= 20)
    #expect(bitmap.countPixels(in: CGRect(x: 14, y: 29, width: 74, height: 13)) { $0 < 75 } >= 20)
    for margin in [CGRect(x: 5, y: 10, width: 7, height: 34), CGRect(x: 90, y: 10, width: 7, height: 34)] {
        #expect(bitmap.countPixels(in: margin) { $0 < 75 } == 0)
    }
}

private struct Bitmap {
    let context: CGContext
    let bytes: UnsafeRawPointer
    let width: Int
    let height: Int

    init(_ diagram: MermaidDiagram, darkBackground: Bool = false) throws {
        let width = Int(ceil(diagram.size.width * 2))
        let height = Int(ceil(diagram.size.height * 2))
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                            bytesPerRow: width * 4, space: space, bitmapInfo: bitmapInfo))
        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        if darkBackground {
            // Bare SVG leaves its background transparent; the containing chat supplies the dark canvas.
            context.setFillColor(CGColor(srgbRed: 0.08, green: 0.08, blue: 0.08, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        context.scaleBy(x: 2, y: 2)
        context.translateBy(x: 0, y: CGFloat(height) / 2 - diagram.size.height)
        diagram.draw(in: context)
        let data = try #require(context.data)
        self.context = context
        bytes = UnsafeRawPointer(data)
        self.width = width
        self.height = height
    }

    var hasVisiblePixels: Bool {
        (0..<height).contains { y in
            (0..<width).contains { x in bytes.load(fromByteOffset: offset(x, y) + 3, as: UInt8.self) != 0 }
        }
    }

    func brightness(atX x: Int, y: Int) -> Int {
        let start = offset(x, y)
        return (0..<3).map { Int(bytes.load(fromByteOffset: start + $0, as: UInt8.self)) }.reduce(0, +) / 3
    }

    func countPixels(in rect: CGRect, satisfying matches: (Int) -> Bool) -> Int {
        var count = 0
        for y in Int(rect.minY * 2)..<Int(rect.maxY * 2) {
            for x in Int(rect.minX * 2)..<Int(rect.maxX * 2) where matches(brightness(atX: x, y: y)) {
                count += 1
            }
        }
        return count
    }

    private func offset(_ x: Int, _ y: Int) -> Int { y * context.bytesPerRow + x * 4 }
}
