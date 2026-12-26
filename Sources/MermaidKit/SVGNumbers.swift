import CoreGraphics

// Scan only SVG's ASCII number grammar; Double alone also accepts spellings such as "nan".
struct SVGNumbers {
    private let bytes: String.UTF8View
    private var cursor: String.UTF8View.Index

    init(_ value: String) {
        bytes = value.utf8
        cursor = bytes.startIndex
    }

    var next: UInt8? { cursor == bytes.endIndex ? nil : bytes[cursor] }

    @discardableResult
    mutating func take(_ byte: UInt8) -> Bool {
        guard next == byte else { return false }
        bytes.formIndex(after: &cursor)
        return true
    }

    @discardableResult
    mutating func skipSpace() -> Bool {
        let start = cursor
        while let byte = next, Self.isSpace(byte) {
            bytes.formIndex(after: &cursor)
        }
        return cursor != start
    }

    static func isSpace(_ byte: UInt8) -> Bool {
        byte == 32 || byte == 9 || byte == 10 || byte == 13
    }

    // Whitespace, a comma, or both separate numbers in attribute lists.
    @discardableResult
    mutating func separator() -> Bool {
        let spaced = skipSpace()
        guard take(44) else { return spaced }
        skipSpace()
        return true
    }

    var startsNumber: Bool {
        guard let byte = next else { return false }
        return (48...57).contains(byte) || byte == 43 || byte == 45 || byte == 46
    }

    private mutating func takeDigits() -> Bool {
        let start = cursor
        while let byte = next, (48...57).contains(byte) {
            bytes.formIndex(after: &cursor)
        }
        return cursor != start
    }

    mutating func number() -> CGFloat? {
        let start = cursor
        if !take(43) { take(45) }
        let integer = takeDigits()
        let fraction = take(46) ? takeDigits() : false
        guard integer || fraction else { return nil }
        if take(101) || take(69) {
            if !take(43) { take(45) }
            guard takeDigits() else { return nil }
        }
        guard let value = Double(String(decoding: bytes[start..<cursor], as: UTF8.self)), value.isFinite else {
            return nil
        }
        return CGFloat(value)
    }

    static func list(_ value: String, count: Int) -> [CGFloat]? {
        var scanner = Self(value)
        scanner.skipSpace()
        var result: [CGFloat] = []
        for index in 0..<count {
            guard index == 0 || scanner.separator(), let number = scanner.number() else { return nil }
            result.append(number)
        }
        scanner.skipSpace()
        return scanner.next == nil ? result : nil
    }

    static func scalar(_ value: String) -> CGFloat? {
        list(value, count: 1)?.first
    }
}
