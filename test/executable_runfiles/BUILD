load("@rules_python//python:py_binary.bzl", "py_binary")
load("@rules_runfiles_group//runfiles_group:runfiles_group_analysis_test.bzl", "runfiles_group_analysis_test")
load("//swift:swift_binary.bzl", "swift_binary")
load("//swift:swift_library.bzl", "swift_library")
load("//swift:swift_test.bzl", "swift_test")
load(":foreign.bzl", "bundle_describer", "foreign_bundle", "foreign_data", "foreign_describer", "python_views")
load(":membership.bzl", "forwarded_outputs_test", "membership_test", "merged_initializers_test", "separate_runfiles_views_test")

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
    require_describer = True,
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

# The bundle's files-to-build are already in its runfiles. Preserve both
# individual file groups even though resource_library also owns nested.txt.
bundle_describer(name = "bundle_describer")

foreign_bundle(
    name = "bundle",
    srcs = [
        "nested.txt",
        "payload.txt",
    ],
)

swift_binary(
    name = "overlap",
    srcs = ["main.swift"],
    data = [
        ":bundle",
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
    require_describer = True,
)

# Unlike data, srcs and deps contribute both runfiles trees, but not their
# files-to-build. A common label across edges must retain both contributions.
foreign_data(
    name = "generated_source",
    default_only = "nested.txt",
    payload = "Generated.swift",
    runtime = "generated-runtime.txt",
)

# The default view has its own finer group. The data view adds a separate
# contribution without replacing that group.
foreign_bundle(
    name = "split_bundle",
    srcs = ["payload.txt"],
    data = ["plugins/entry.py"],
)

swift_binary(
    name = "described_inputs",
    srcs = [":generated_source"],
    deps = [
        ":foreign_alias",
        ":split_bundle",
    ],
)

# Swift also ships the extra output. Keep the original payload.txt group
# so the direct and transitive data edges agree on its owner.
foreign_bundle(
    name = "extra_output_bundle",
    srcs = ["payload.txt"],
    extra_outputs = ["Resource.swift"],
)

swift_binary(
    name = "mixed_inputs",
    srcs = [":generated_source"],
    data = [
        "payload.txt",
        ":extra_output_bundle",
        ":generated_source",
    ],
    deps = [":generated_source"],
)

runfiles_group_analysis_test(
    name = "described_inputs_test",
    binaries = [
        ":described_inputs",
        ":mixed_inputs",
    ],
    overlapping_group_behavior = "error",
    require_describer = True,
)

# A Swift executable in data already owns its runfiles. Its shared Swift runtime
# must stay in the same group as the parent's instead of being claimed twice.
swift_binary(
    name = "nested_reader",
    srcs = ["main.swift"],
    data = [":reader"],
    features = select({
        "@platforms//os:linux": ["-swift.static_stdlib"],
        "//conditions:default": [],
    }),
    deps = ["//swift/runfiles"],
)

runfiles_group_analysis_test(
    name = "nested_reader_test",
    binaries = [":nested_reader"],
    overlapping_group_behavior = "error",
    require_describer = True,
)

# The child names its runtime group after itself. Swift additionally ships
# its files-to-build, which must not change the child's group membership.
[foreign_data(
    name = name,
    payload = name + "-output.txt",
    reverse_aliases = name == "reordered",
    runtime = name + "-runtime.txt",
) for name in [
    "published",
    "reordered",
]]

[swift_binary(
    name = "with_" + name,
    srcs = [":generated_source"],
    data = [":" + name],
) for name in [
    "published",
    "reordered",
]]

forwarded_outputs_test(
    name = "preserve_child_group_with_extra_outputs_test",
    binary = ":with_published",
    child = ":published",
)

forwarded_outputs_test(
    name = "preserve_child_group_with_reordered_aliases_test",
    binary = ":with_reordered",
    child = ":reordered",
)

# Bazel computes Python initializers over the complete Swift runfiles tree.
py_binary(
    name = "python_child",
    srcs = ["plugins/entry.py"],
    legacy_create_init = True,
    main = "plugins/entry.py",
)

swift_binary(
    name = "with_python_plugins",
    srcs = [":generated_source"],
    data = [
        "plugins/__init__.py",
        "plugins/nested/plugin.py",
        ":python_child",
    ],
)

merged_initializers_test(
    name = "preserve_python_initializer_supplier_test",
    binary = ":with_python_plugins",
    expect_nested = True,
)

[python_views(
    name = view + "_supplier",
    child = ":python_child",
    initializer = "plugins/__init__.py",
    supply_data = view == "data",
) for view in [
    "data",
    "default",
]]

[swift_binary(
    name = "inner_" + view + "_supplier",
    srcs = [":generated_source"],
    data = [":" + view + "_supplier"],
    features = ["swift.static_stdlib"],
) for view in [
    "data",
    "default",
]]

[swift_binary(
    name = "with_" + view + "_supplier",
    srcs = [":generated_source"],
    data = [
        ":inner_" + view + "_supplier",
        "plugins/nested/plugin.py",
    ],
) for view in [
    "data",
    "default",
]]

[merged_initializers_test(
    name = ("retain_data" if view == "data" else "ignore_default") + "_only_initializer_supplier_test",
    binary = ":with_" + view + "_supplier",
    expect_nested = view == "data",
) for view in [
    "data",
    "default",
]]

separate_runfiles_views_test(
    name = "preserve_distinct_deps_and_srcs_pieces_test",
    binary = ":described_inputs",
    children = [
        ":foreign_alias",
        ":generated_source",
    ],
    forwarded = "payload.txt",
)

# Python skips __pycache__ itself when synthesizing initializers. A Swift
# executable with that name must still detect a dormant supplier in data.
swift_binary(
    name = "__pycache__",
    srcs = [":generated_source"],
    data = [
        "plugins/nested/plugin.py",
        ":data_supplier",
    ],
    features = ["swift.static_stdlib"],
)

merged_initializers_test(
    name = "preserve_initializer_supplier_for_pycache_executable_test",
    binary = ":__pycache__",
    expect_nested = True,
)
