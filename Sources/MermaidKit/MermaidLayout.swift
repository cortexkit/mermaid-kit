#if os(iOS)
import CoreGraphics
import Foundation
import MermaidCore

extension MermaidDiagram {
    /// Measures and prepares the drawing together. Call off the main thread.
    /// A nil result means the caller should keep the original code block.
    public static func make(source: String, width: CGFloat, dark: Bool) -> Self? {
        guard (160...2048).contains(width), !source.isEmpty, source.utf8.count <= 16_384 else { return nil }
        var text = source
        return text.withUTF8 { input in
            // Reserve the engine's maximum, but copy only the initialized bytes.
            let capacity = 2_097_152
            let output = UnsafeMutablePointer<UInt8>.allocate(capacity: capacity)
            defer { output.deallocate() }
            let length = mermaid_kit_svg(input.baseAddress, input.count, Float(width), dark ? 1 : 0,
                                         output, capacity)
            guard length > 0, length <= capacity else { return nil }
            return Self(svg: Data(bytes: output, count: length))
        }
    }
}
#endif
