import Foundation

/// Typed view over the original app's `clients[].days[].blocks[]` JSON.
/// Unknown keys are retained so importing and saving does not discard legacy data.
struct ProgramDay: Identifiable, Equatable {
    var id: String
    var name: String
    var blocks: [ProgramBlock]
    var extra: [String: JSONValue]

    init(name: String = "Тренировка", blocks: [ProgramBlock] = [], extra: [String: JSONValue] = [:]) {
        self.id = UUID().uuidString
        self.name = name
        self.blocks = blocks
        self.extra = extra
    }

    init(json: JSONValue) {
        let fields = json.object ?? [:]
        id = fields["_swiftID"]?.string ?? UUID().uuidString
        name = fields["name"]?.string ?? "Тренировка"
        blocks = (fields["blocks"]?.array ?? []).map(ProgramBlock.init(json:))
        extra = fields.filter { !["name", "blocks", "_swiftID"].contains($0.key) }
    }

    var json: JSONValue {
        var value = extra
        value["name"] = .string(name)
        value["blocks"] = .array(blocks.map(\.json))
        return .object(value)
    }
}

struct ProgramBlock: Identifiable, Equatable {
    var id: String
    var type: String
    var exerciseId: String
    var exA: String
    var exB: String
    var sets: Int
    var reps: String
    var rest: Int
    var extra: [String: JSONValue]

    init(type: String = "single") {
        id = UUID().uuidString
        self.type = type
        exerciseId = ""
        exA = ""
        exB = ""
        sets = 3
        reps = "12-15"
        rest = 90
        extra = [:]
    }

    init(json: JSONValue) {
        let fields = json.object ?? [:]
        id = UUID().uuidString
        type = fields["type"]?.string ?? "single"
        exerciseId = fields["exerciseId"]?.string ?? ""
        exA = fields["exA"]?.string ?? ""
        exB = fields["exB"]?.string ?? ""
        sets = Int(fields["sets"]?.number ?? 3)
        reps = fields["reps"]?.string ?? "12-15"
        rest = Int(fields["rest"]?.number ?? 90)
        extra = fields.filter { !["type", "exerciseId", "exA", "exB", "sets", "reps", "rest"].contains($0.key) }
    }

    var json: JSONValue {
        var value = extra
        value["type"] = .string(type)
        value["sets"] = .number(Double(sets))
        value["reps"] = .string(reps)
        value["rest"] = .number(Double(rest))
        if type == "single" { value["exerciseId"] = .string(exerciseId) }
        else { value["exA"] = .string(exA); value["exB"] = .string(exB) }
        return .object(value)
    }
}

extension JSONValue {
    var number: Double? { if case .number(let value) = self { return value }; return nil }
    var array: [JSONValue]? { if case .array(let value) = self { return value }; return nil }
}

extension LegacyRecord {
    var programDays: [ProgramDay] {
        if let values = fields["days"]?.array { return values.map(ProgramDay.init(json:)) }
        if let legacyProgram = fields["program"]?.array {
            return [ProgramDay(name: "Тренировка 1", blocks: legacyProgram.map(ProgramBlock.init(json:)))]
        }
        return [ProgramDay(name: "Тренировка 1")]
    }
}
