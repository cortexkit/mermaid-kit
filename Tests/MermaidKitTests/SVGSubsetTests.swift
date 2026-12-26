import Foundation
import Testing
@testable import MermaidKit

private struct Mutation: Sendable, CustomTestStringConvertible {
    let name: String
    let original: String
    let replacement: String
    let fixture: String

    var testDescription: String { name }

    init(_ name: String, _ original: String, _ replacement: String, fixture: String = "probe-unicode") {
        self.name = name
        self.original = original
        self.replacement = replacement
        self.fixture = fixture
    }

    func bytes() throws -> Data {
        var source = try #require(String(data: fixtureData(fixture), encoding: .utf8))
        let range = try #require(source.range(of: original))
        source.replaceSubrange(range, with: replacement)
        return Data(source.utf8)
    }

    static let refusals: [Self] = [
        .init("unknown element", "<path", "<circle"),
        .init("unknown path attribute", "<path", "<path opacity=\"1\""),
        .init("curve command", "L57.81 76.6", "C57.81 60 57.81 70 57.81 76.6"),
        .init("relative path command", "L57.81 76.6", "l0 39.1"),
        .init("named color", "stroke=\"#858689\"", "stroke=\"red\""),
        .init("NaN coordinate", "M57.81 37.5", "MNaN 37.5"),
        .init("infinite width", "stroke-width=\"1.5\"", "stroke-width=\"1e999\""),
        .init("nested markup in a label", "&amp;", "<g/>&amp;"),
        .init("malformed XML", "</svg>", "</sv"),
        .init("non-whitespace outside text", "</g>", "unexpected characters</g>"),
        .init("nonzero viewBox origin", "viewBox=\"0 0", "viewBox=\"0 1"),
        .init("mismatched viewBox size", "viewBox=\"0 0 115.63", "viewBox=\"0 0 115.64"),
        .init("oversize canvas", "width=\"115.63\" height=\"119\" viewBox=\"0 0 115.63 119\"",
              "width=\"115.63\" height=\"4097\" viewBox=\"0 0 115.63 4097\""),
        .init("wrong default namespace", "http://www.w3.org/2000/svg", "urn:not-svg"),
        .init("namespace redefinition", "<g>", "<g xmlns=\"http://www.w3.org/2000/svg\">"),
        .init("namespace prefix", "<path", "<p:path xmlns:p=\"http://www.w3.org/2000/svg\""),
        .init("unsupported weight", "font-size=\"13\"", "font-size=\"13\" font-weight=\"950\""),
        .init("unsupported anchor", "text-anchor=\"middle\"", "text-anchor=\"center\""),
        .init("out-of-range alpha", "font-size=\"13\"", "font-size=\"13\" fill-opacity=\"1.01\""),
        .init("DOCTYPE without entities", "<svg", "<!DOCTYPE svg><svg"),
        .init("internal entity declaration", "<svg", "<!DOCTYPE svg [<!ENTITY secret 'x'>]><svg"),
        .init("unknown entity reference", "&amp;", "&secret;"),
        .init("comment", "<g>", "<g><!-- comment -->"),
        .init("processing instruction", "<g>", "<g><?demo instruction?>"),
        .init("CDATA", "&amp;", "<![CDATA[&]]>"),
    ] + [
        "rotate(10)", "scale(0.92 0.9)", "scale(0.92,0.92)", "scale(-1)", "scale(0)", "scale(NaN)", "scale(1e999)",
        "scale(1.01)", "scale(0.92) translate(0 1)", "translate(1)", "translate(1,,2)", "translate(1 2 3)",
    ].map { .init($0, "scale(0.92)", $0, fixture: "preview-handoff-dark") }

    static let spanRefusals: [Self] = [
        ("nested tspan", "First line", #"<tspan x="50.79" y="22.5">nested</tspan>"#),
        ("unknown tspan attribute", "<tspan x=", #"<tspan style="color:red" x="#),
        ("text before tspans", "><tspan", ">outside<tspan"),
        ("text between tspans", "</tspan><tspan", "</tspan>outside<tspan"),
        ("text after tspans", "</tspan></text>", "</tspan>outside</text>"),
        ("tspan outside text", "</g>", #"<tspan x="50.79" y="22.5">outside</tspan></g>"#),
        ("unknown child of text", #"<tspan x="50.79" y="22.5">First line</tspan>"#,
         #"<span x="50.79" y="22.5">First line</span>"#),
        ("missing tspan baseline", #" y="22.5""#, ""),
        ("unsupported relative baseline", #"y="22.5""#, #"dy="1em""#),
        ("coordinate list", #"y="22.5""#, #"y="22.5 40.5""#),
        ("tspans with a positioned parent", #"<text x="50.79""#, #"<text x="50.79" y="22.5""#),
        ("missing parent baseline without spans", #"<tspan x="50.79" y="22.5">First line</tspan><tspan x="50.79" y="40.5">Second line</tspan>"#, " "),
    ].map { name, original, replacement in
        .init(name, original, replacement, fixture: "phone-break")
    }
}

@Test(arguments: Mutation.refusals)
private func refusesEntireMutatedDiagram(_ mutation: Mutation) throws {
    #expect(MermaidDiagram(svg: try mutation.bytes()) == nil)
}

@Test(arguments: Mutation.spanRefusals)
private func refusesUnsupportedSpanMarkup(_ mutation: Mutation) throws {
    #expect(MermaidDiagram(svg: try mutation.bytes()) == nil)
}

@Test private func refusesMoreThan400Paths() throws {
    let line = ##"<path d="M57.81 81.5 L54.11 73 L61.51 73 Z" fill="#858689"/>"##
    let bytes = try Mutation("401 paths", line, String(repeating: line, count: 396)).bytes()
    #expect(MermaidDiagram(svg: bytes) == nil)
}

@Test private func refusesMoreThan400Texts() throws {
    let line = #"<text x="0" y="0" font-size="13">a</text>"#
    let bytes = try Mutation("401 texts", "</g>", String(repeating: line, count: 399) + "</g>").bytes()
    #expect(MermaidDiagram(svg: bytes) == nil)
}

@Test private func countsSpansAndTheirParentAgainstTextCap() throws {
    let span = #"<tspan x="50.79" y="22.5">First line</tspan>"#
    let atLimit = try Mutation("400 text elements", span, String(repeating: span, count: 398), fixture: "phone-break").bytes()
    let aboveLimit = try Mutation("401 text elements", span, String(repeating: span, count: 399), fixture: "phone-break").bytes()
    let diagram = try #require(MermaidDiagram(svg: atLimit))
    #expect(diagram.accessibilityLabels.count == 399)
    #expect(MermaidDiagram(svg: aboveLimit) == nil)
}

@Test private func refusesMoreThan2MiB() throws {
    let bytes = try Mutation("over 2 MiB", "</svg>", String(repeating: " ", count: 2 * 1024 * 1024) + "</svg>").bytes()
    #expect(MermaidDiagram(svg: bytes) == nil)
}

@Test private func acceptsCommaSeparatedTranslation() throws {
    let bytes = try Mutation("comma", "translate(0 32)", "translate(0,32)", fixture: "probe-pie").bytes()
    let translated = try #require(MermaidSVG(bytes))
    let measured = try #require(MermaidSVG(fixtureData("probe-pie")))
    #expect(translated.items.map(\.transform) == measured.items.map(\.transform))
}

@Test private func acceptsBuiltInAndNumericReferencesAsLabelCharacters() throws {
    let bytes = try Mutation("references", "&amp;", "&amp; &lt;&gt;&quot;&apos; &#38; &#x26;").bytes()
    let diagram = try #require(MermaidDiagram(svg: bytes))
    #expect(diagram.accessibilityLabels.first == "España & <>\"' & & 東京")
}

@Test private func acceptsWhitespaceOutsideSpans() throws {
    let bytes = try Mutation("whitespace", "</tspan><tspan", "</tspan> \n\t <tspan", fixture: "phone-break").bytes()
    let diagram = try #require(MermaidDiagram(svg: bytes))
    #expect(diagram.accessibilityLabels == ["First line", "Second line"])
}
