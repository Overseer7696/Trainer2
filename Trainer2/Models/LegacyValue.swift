import Foundation

/// JSON value that can preserve fields from the original HTML app even before
/// every legacy field has a dedicated Swift model.
enum JSONValue: Codable, Equatable {
    case string(String), number(Double), bool(Bool), object([String: JSONValue]), array([JSONValue]), null
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([String: JSONValue].self) { self = .object(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .null }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }
    var string: String? { if case .string(let v) = self { return v }; return nil }
    var object: [String: JSONValue]? { if case .object(let v) = self { return v }; return nil }
    var bool: Bool? { if case .bool(let v) = self { return v }; return nil }
    var strings: [String]? { if case .array(let v) = self { return v.compactMap(\.string) }; return nil }
}

struct LegacyRecord: Identifiable, Codable, Equatable {
    var id: String { fields["id"]?.string ?? fields["clientId"]?.string ?? name }
    var fields: [String: JSONValue]
    init(fields: [String: JSONValue]) { self.fields = fields }
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        fields = try container.decode([String: JSONValue].self)
    }
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(fields)
    }
    var name: String { fields["name"]?.string ?? fields["clientName"]?.string ?? "Без названия" }
    var subtitle: String {
        fields["goal"]?.string ?? fields["muscles"]?.string ?? fields["date"]?.string ?? ""
    }
    var status: String { fields["status"]?.string ?? "active" }
    var category: String { fields["category"]?.string ?? "" }
    var muscles: String { fields["muscles"]?.string ?? "" }
    var photo: String { fields["photo"]?.string ?? "" }
    var schema: String { fields["schema"]?.string ?? "" }
    var technique: [String] { fields["technique"]?.strings ?? [] }
    var mistakes: [String] { fields["mistakes"]?.strings ?? [] }
    var tip: String { fields["tip"]?.string ?? "" }
    var isFavorite: Bool { fields["favorite"]?.bool ?? false }
    var isCustom: Bool { fields["custom"]?.bool ?? false }
}

struct TrainerData: Codable {
    var clients: [LegacyRecord] = []
    var exercises: [LegacyRecord] = []
    var workouts: [LegacyRecord] = []
    var schedule: [LegacyRecord] = []
    var settings: [String: JSONValue] = ["theme": .string("light")]

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clients = try c.decodeIfPresent([LegacyRecord].self, forKey: .clients) ?? []
        exercises = try c.decodeIfPresent([LegacyRecord].self, forKey: .exercises) ?? []
        workouts = try c.decodeIfPresent([LegacyRecord].self, forKey: .workouts) ?? []
        schedule = try c.decodeIfPresent([LegacyRecord].self, forKey: .schedule) ?? []
        settings = try c.decodeIfPresent([String: JSONValue].self, forKey: .settings) ?? [:]
    }
    enum CodingKeys: String, CodingKey { case clients, exercises, workouts, schedule, settings }
}
