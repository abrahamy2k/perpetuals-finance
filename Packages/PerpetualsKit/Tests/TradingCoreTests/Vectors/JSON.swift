import Foundation

/// A parsed JSON document, read without bridging through `NSNumber`, so numbers and
/// booleans behave the same on every platform. Decimal values in the vectors are strings.
enum JSON: Decodable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSON])
    case object([String: JSON])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode([JSON].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSON].self))
        }
    }

    subscript(key: String) -> JSON {
        if case .object(let object) = self { return object[key] ?? .null }
        return .null
    }

    func has(_ key: String) -> Bool {
        if case .object(let object) = self { return object[key] != nil }
        return false
    }

    var array: [JSON] {
        if case .array(let array) = self { return array }
        return []
    }

    var object: [String: JSON] {
        if case .object(let object) = self { return object }
        return [:]
    }

    var string: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    var text: String {
        string ?? ""
    }

    var int: Int? {
        if case .number(let value) = self { return Int(exactly: value) }
        return nil
    }

    /// A number as a double, for epoch milliseconds that are whole but beyond `Int` on every platform.
    var number: Double? {
        if case .number(let value) = self { return value }
        return nil
    }

    var bool: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    var isNull: Bool {
        self == .null
    }

    /// Ids of every case in the document: string `id` fields that contain a period.
    var vectorIds: [String] {
        switch self {
        case .array(let items):
            return items.flatMap(\.vectorIds)
        case .object(let object):
            var ids: [String] = []
            if let id = object["id"]?.string, id.contains(".") { ids.append(id) }
            for key in object.keys.sorted() {
                ids += object[key]?.vectorIds ?? []
            }
            return ids
        default:
            return []
        }
    }
}
