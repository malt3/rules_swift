load("@rules_runfiles_group//runfiles_group:runfiles_group_analysis_test.bzl", "runfiles_group_analysis_test")
load("//swift:swift_binary.bzl", "swift_binary")
load("//swift:swift_library.bzl", "swift_library")
load("//swift:swift_test.bzl", "swift_test")
load(":foreign.bzl", "foreign_data", "foreign_describer")
load(":membership.bzl", "membership_test")

foreign_describer(name = "foreign_describer")

foreign_data(
    name = "foreign",
    default_only = "Resource.swift",
    payload = "foreign-output.txt",
    runtime = "foreign-runtime.txt",
)

swift_library(
    name = "resource_library",
    srcs = ["Resource.swift"],
    data = ["nested.txt"],
)

alias(
    name = "foreign_alias",
    actual = ":foreign",
)

swift_binary(
    name = "reader",
    srcs = ["main.swift"],
    data = [
        "payload.txt",
        ":foreign_alias",
    ],
    features = select({
        "@platforms//os:linux": ["-swift.static_stdlib"],
        "//conditions:default": [],
    }),
    deps = [
        ":resource_library",
        "//swift/runfiles",
    ],
)

swift_test(
    name = "reader_test",
    srcs = ["main.swift"],
    data = [
        "payload.txt",
        ":foreign_alias",
    ],
    discover_tests = False,
    features = select({
        "@platforms//os:linux": ["-swift.static_stdlib"],
        "//conditions:default": [],
    }),
    deps = [
        ":resource_library",
        "//swift/runfiles",
    ],
)

[runfiles_group_analysis_test(
    name = binary + "_coverage_test",
    binaries = [binary],
    overlapping_group_behavior = "error",
) for binary in [
    "reader",
    "reader_test",
]]

[membership_test(
    name = binary + "_membership_test",
    binary = binary,
    foreign = ":foreign_alias",
    foreign_output = "foreign-output.txt",
    foreign_runtime = "foreign-runtime.txt",
    library = ":resource_library",
    overlapping_resource = binary == "overlap",
    payload = "payload.txt",
    required_libraries = [] if binary == "overlap" else select({
        "@platforms//os:linux": [
            "libswiftCore.so",
            "libFoundation.so",
        ],
        "//conditions:default": [],
    }),
    resource = "nested.txt",
) for binary in [
    "reader",
    "reader_test",
    "overlap",
]]

# The same runtime file arrives through two legitimate owners.
swift_binary(
    name = "overlap",
    srcs = ["main.swift"],
    data = [
        "nested.txt",
        "payload.txt",
        ":foreign_alias",
    ],
    deps = [
        ":resource_library",
        "//swift/runfiles",
    ],
)

runfiles_group_analysis_test(
    name = "overlap_test",
    binaries = [":overlap"],
    overlapping_group_behavior = "warn",
)

# Unlike data, srcs and deps contribute both runfiles trees, but not their
# files-to-build. A common label across edges must retain both contributions.
foreign_data(
    name = "generated_source",
    default_only = "nested.txt",
    payload = "Generated.swift",
    runtime = "generated-runtime.txt",
)

swift_binary(
    name = "described_inputs",
    srcs = [":generated_source"],
    deps = [":foreign_alias"],
)

swift_binary(
    name = "mixed_inputs",
    srcs = [":generated_source"],
    data = [":generated_source"],
    deps = [":generated_source"],
)

runfiles_group_analysis_test(
    name = "described_inputs_test",
    binaries = [
        ":described_inputs",
        ":mixed_inputs",
    ],
    overlapping_group_behavior = "error",
)
