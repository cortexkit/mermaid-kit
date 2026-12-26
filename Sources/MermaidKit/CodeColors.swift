import Foundation
#if os(iOS)
import MermaidCore
#endif

/// Which parts of a piece of code have a color, by the highlighter that
/// Alfonso draws code with on every device.
public enum CodeColors {
    public enum Kind: UInt32, Sendable, CaseIterable {
        /// A keyword, or the name of a tag.
        case keyword = 1
        case string
        /// A number or a constant.
        case number
        /// The name of a function, type, property or attribute.
        case name
        case comment
        case added
        case removed
    }

    public struct Part: Equatable, Sendable {
        public let range: NSRange
        public let kind: Kind
    }

    #if os(iOS)
    /// The parts in order. Empty for a language that nobody knows; `language`
    /// is the word after a Markdown fence. Under a millisecond for a thousand
    /// lines, so call it off the main thread for a long file.
    public static func parts(of code: String, language: String) -> [Part] {
        guard !code.isEmpty, code.utf8.count <= 1 << 20, !language.isEmpty, language.utf8.count <= 64 else { return [] }
        var code = code, language = language
        return code.withUTF8 { code in
            language.withUTF8 { language in
                // Each part has at least one byte, and most have several.
                var capacity = max(384, code.count)
                while true {
                    let words = [UInt32](unsafeUninitializedCapacity: capacity) { buffer, count in
                        count = mermaid_kit_code_parts(code.baseAddress, code.count, language.baseAddress, language.count,
                                                       buffer.baseAddress, capacity)
                    }
                    if words.isEmpty, capacity < code.count * 3 { capacity = code.count * 3; continue }
                    return read(words)
                }
            }
        }
    }
    #endif

    /// The parts from the library's words, three for each.
    static func read(_ words: [UInt32]) -> [Part] {
        stride(from: 0, to: words.count - words.count % 3, by: 3).compactMap { at in
            Kind(rawValue: words[at + 2]).map {
                Part(range: NSRange(location: Int(words[at]), length: Int(words[at + 1])), kind: $0)
            }
        }
    }
}
