import BazelRunfiles
import Foundation

let runfiles = try Runfiles.create()
let url = try runfiles.rlocation("rules_swift/test/executable_runfiles/payload.txt")
let payload = try String(contentsOf: url, encoding: .utf8)
precondition(payload == "swift runfiles fixture\n")
print(payload, terminator: "")
let nested = try runfiles.rlocation("rules_swift/test/executable_runfiles/nested.txt")
let nestedPayload = try String(contentsOf: nested, encoding: .utf8)
precondition(nestedPayload == "transitive swift fixture\n")
let foreign = try runfiles.rlocation("rules_swift/test/executable_runfiles/foreign-runtime.txt")
let foreignPayload = try String(contentsOf: foreign, encoding: .utf8)
precondition(foreignPayload == "foreign data\n")
for path in ["rules_swift/foreign-alias", "foreign-root-alias"] {
    let aliased = try String(contentsOf: runfiles.rlocation(path), encoding: .utf8)
    precondition(aliased == foreignPayload)
}
