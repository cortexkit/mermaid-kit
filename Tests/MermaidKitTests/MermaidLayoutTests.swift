#if os(iOS)
import CoreGraphics
import Foundation
import MermaidKit
import Testing

@Test(arguments: [false, true])
func prepareFromFencedSource(dark: Bool) throws {
    let diagram = try #require(MermaidDiagram.make(
        source: "flowchart TD\n  A[\"España & 東京\"] --> B[\"İstanbul\"]", width: 346, dark: dark))
    #expect(diagram.size == CGSize(width: 115.63, height: 119))
    #expect(diagram.accessibilityLabels == ["España & 東京", "İstanbul"])
}

@Test func sourceRemainsCodeIfTheEngineCannotLayItOut() {
    for width: CGFloat in [159, 2049, .infinity, .nan] {
        #expect(MermaidDiagram.make(source: "flowchart TD\n A-->B", width: width, dark: false) == nil)
    }
    let padded = "flowchart TD\n A-->B" + String(repeating: " ", count: 16_384)
    for source in [padded, "", "unsupportedDiagram\n A --> B"] {
        #expect(MermaidDiagram.make(source: source, width: 346, dark: false) == nil)
    }
}
#endif
