// Exercise the packaged C interface on the simulator, including the exact
// input length, without going through a second diagram parser.
import Foundation
import MermaidCore

struct Vector: Decodable {
    struct Repetition: Decodable {
        let text: String
        let count: Int
    }

    let name: String
    let source: String
    let append: Repetition?
    let width: Float
    let dark: Bool
    let svg: String?

    func render() -> Data? {
        var text = source
        if let append { text += String(repeating: append.text, count: append.count) }
        var buffer = [UInt8](repeating: 0, count: 2_097_152)
        let count = text.withUTF8 { input in
            buffer.withUnsafeMutableBufferPointer { output in
                mermaid_kit_svg(input.baseAddress, input.count, width, dark ? 1 : 0,
                                output.baseAddress, output.count)
            }
        }
        guard count > 0 else { return nil }
        precondition(count <= buffer.count)
        return Data(buffer.prefix(count))
    }
}

@main struct Check {
    static func main() throws {
        let args = CommandLine.arguments
        guard args.count == 3, args[1] == "verify" || args[1] == "capture" else {
            fatalError("Expected verify or capture and the directory holding cases.json")
        }
        let folder = URL(fileURLWithPath: args[2], isDirectory: true)
        let data = try Data(contentsOf: folder.appendingPathComponent("cases.json"))
        let cases = try JSONDecoder().decode([Vector].self, from: data)
        precondition(Set(cases.map(\.name)).count == cases.count && cases.count == 9)
        var drawn = 0
        for item in cases {
            let result = item.render()
            guard let file = item.svg else {
                precondition(result == nil, "Expected a refusal for \(item.name)")
                continue
            }
            guard let result else { fatalError("Unexpected refusal for \(item.name)") }
            precondition(file == "\(item.name).svg" && !file.contains("/"))
            let url = folder.appendingPathComponent(file)
            if args[1] == "capture" {
                try result.write(to: url, options: .withoutOverwriting)
            } else {
                let expected = try Data(contentsOf: url)
                precondition(expected == result, "Changed SVG for \(item.name)")
            }
            print("\(item.name): \(result.count) bytes")
            drawn += 1
        }
        precondition(drawn == 7)
        print("\(args[1]): \(drawn) diagrams, \(cases.count - drawn) refusals")
    }
}
