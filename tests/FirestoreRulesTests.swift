// Created by Sébastien DAGUIN
// Run against the local demo emulator, with firebase/firestore.rules loaded.

import Foundation

typealias JSON = [String: Any]
let root = "projects/demo-noctis-feedback/databases/(default)/documents"
let endpoint = "http://127.0.0.1:18641/v1/" + root
let client = URLSession(configuration: .ephemeral)

func request(_ suffix: String, method: String = "GET", json: JSON? = nil, status expected: Int) async throws {
    var request = URLRequest(url: URL(string: endpoint + suffix)!)
    request.httpMethod = method
    request.timeoutInterval = 10
    if let json {
        request.httpBody = try JSONSerialization.data(withJSONObject: json)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }
    let (_, response) = try await client.data(for: request)
    let status = (response as? HTTPURLResponse)?.statusCode
    precondition(status == expected, "Expected HTTP \(expected), received \(String(describing: status)) for \(suffix)")
}

func string(_ value: String) -> JSON { ["stringValue": value] }

func writes(_ id: String, extra: JSON = [:]) -> [JSON] {
    let expiry = ["timestampValue": Date.now.addingTimeInterval(90 * 86_400).ISO8601Format()]
    let fields: JSON = [
        "id": string(id), "reason": string("incorrect"), "schemaVersion": ["integerValue": "1"],
        "status": string("pending"), "locale": string("fr"), "usedTools": ["arrayValue": ["values": []]],
        "includesConversationContent": ["booleanValue": false], "expiresAt": expiry
    ]
    func write(_ path: String, _ fields: JSON, timestamp: String) -> JSON {
        ["update": ["name": root + "/" + path, "fields": fields],
         "updateTransforms": [["fieldPath": timestamp, "setToServerValue": "REQUEST_TIME"]]]
    }
    return [
        write("feedback_reports/" + id, fields.merging(extra) { _, rhs in rhs }, timestamp: "createdAt"),
        write("feedback_receipts/" + id, ["expiresAt": expiry], timestamp: "createdAt"),
        write("feedback_limits/intake", ["lastID": string(id)], timestamp: "updatedAt")
    ]
}

func commit(_ writes: [JSON], status: Int) async throws {
    try await request(":commit", method: "POST", json: ["writes": writes], status: status)
}

let id = UUID().uuidString.lowercased()
try await Task.sleep(for: .seconds(2.1))
for invalid: JSON in [
    ["reason": string("unknown")], ["schemaVersion": ["integerValue": "2"]], ["status": string("resolved")],
    ["extra": string("synthetic")], ["assistantResponse": string("synthetic")], ["userPrompt": string("synthetic")],
    ["comment": string(String(repeating: "x", count: 1001))], ["expiresAt": ["timestampValue": Date.now.ISO8601Format()]],
    ["usedTools": ["arrayValue": ["values": [string("unknown")]]]]
] {
    try await commit(writes(id, extra: invalid), status: 403)
}
try await commit([writes(id)[0]], status: 403)
try await commit([writes(id)[1]], status: 403)
try await commit([writes(id)[2]], status: 403)
try await request("/feedback_receipts/" + id, status: 404)
try await commit(writes(id), status: 200)
try await request("/feedback_receipts/" + id, status: 200)
try await request("/feedback_reports/" + id, status: 403)
try await request("/feedback_limits/intake", status: 403)
try await request("/feedback_reports", status: 403)
try await request("/feedback_receipts", status: 403)
try await request("/feedback_reports/" + id, method: "DELETE", status: 403)
try await commit(writes(id), status: 403)
let second = UUID().uuidString.lowercased()
try await commit(writes(second), status: 403)
try await Task.sleep(for: .seconds(2.1))
try await commit(writes(second, extra: ["includesConversationContent": ["booleanValue": true],
                                        "userPrompt": string("Synthetic edited question")]), status: 200)
print("Firestore emulator passed: atomic intake, consent, validation, receipt, rate limit and private reports.")
