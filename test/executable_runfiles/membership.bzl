"""Check file ownership through the public packaging aspect."""

load("@rules_runfiles_group//runfiles_group:identity_packager.bzl", "RunfilesGroupIdentityInfo", "runfiles_groups_identity_aspect")
load("@rules_runfiles_group//runfiles_group:packager.bzl", "packager")

def _impl(ctx):
    target = ctx.attr.binary
    resolved = packager.finalize(ctx, target[RunfilesGroupIdentityInfo], packager.IDENTITY_OPS, aspect_hints = [])
    expected = {
        target.label: [target[DefaultInfo].files_to_run.executable],
        ctx.attr.payload.label: [ctx.file.payload],
        ctx.attr.foreign.label: [ctx.file.foreign_output, ctx.file.foreign_runtime],
        ctx.attr.library.label: [ctx.file.resource],
    }

    if ctx.attr.overlapping_resource:
        expected[ctx.attr.resource.label] = [ctx.file.resource]

    # Use the actual link runfiles as the oracle, independently of the new output group.
    known_files = [f for files in expected.values() for f in files]
    libraries = [
        f
        for f in target[DefaultInfo].default_runfiles.files.to_list()
        if f not in known_files and (f.extension in ["so", "dylib", "dll"] or ".so." in f.basename)
    ]
    if libraries:
        expected["rules_swift#dynamic_libraries"] = libraries
    actual = {g.name: packager.files(g.handle).to_list() for g in resolved.groups}
    actual = {k: sorted([f.path for f in v]) for k, v in actual.items()}
    expected = {k: sorted([f.path for f in v]) for k, v in expected.items()}
    library_names = [f.basename for f in libraries]
    missing = [name for name in ctx.attr.required_libraries if name not in library_names]
    success = not missing and actual == expected and resolved.executable_group == target.label
    return [AnalysisTestResultInfo(
        success = success,
        message = "missing libraries {}, expected {} for {}, got {} for {}".format(
            missing,
            expected,
            target.label,
            actual,
            resolved.executable_group,
        ),
    )]

membership_test = rule(
    implementation = _impl,
    analysis_test = True,
    attrs = {
        "foreign": attr.label(),
        "foreign_output": attr.label(allow_single_file = True),
        "foreign_runtime": attr.label(allow_single_file = True),
        "binary": attr.label(aspects = [runfiles_groups_identity_aspect]),
        "library": attr.label(),
        "resource": attr.label(allow_single_file = True),
        "required_libraries": attr.string_list(),
        "overlapping_resource": attr.bool(),
        "payload": attr.label(allow_single_file = True),
    },
)

def _forwarded_outputs_impl(ctx):
    child = ctx.attr.child
    target = ctx.attr.binary
    resolved = packager.finalize(ctx, target[RunfilesGroupIdentityInfo], packager.IDENTITY_OPS, aspect_hints = [])
    trees = {g.name: packager.runfiles(ctx, g.handle) for g in resolved.groups}
    groups = {name: tree.files.to_list() for name, tree in trees.items()}
    expected = {
        child.label: child[DefaultInfo].default_runfiles.files.to_list(),
        "rules_swift#outputs/" + str(child.label): child[DefaultInfo].files.to_list(),
    }
    actual = {name: groups.get(name) for name in expected}
    aliases = trees[child.label].symlinks.to_list() if child.label in trees else []
    return [AnalysisTestResultInfo(
        success = actual == expected and aliases == child[DefaultInfo].default_runfiles.symlinks.to_list(),
        message = "Expected independent runtime and output groups {}, got {}".format(expected, actual),
    )]

forwarded_outputs_test = rule(
    implementation = _forwarded_outputs_impl,
    analysis_test = True,
    attrs = {
        "binary": attr.label(aspects = [runfiles_groups_identity_aspect]),
        "child": attr.label(),
    },
)

def _merged_initializers_impl(ctx):
    target = ctx.attr.binary
    resolved = packager.finalize(ctx, target[RunfilesGroupIdentityInfo], packager.IDENTITY_OPS, aspect_hints = [])
    trees = [packager.runfiles(ctx, g.handle) for g in resolved.groups]

    # A union of per-group empty_filenames misses the nested package and
    # invents a second initializer for the package with an explicit one.
    merged = ctx.runfiles().merge_all(trees).empty_filenames.to_list()
    expected = target[DefaultInfo].default_runfiles.empty_filenames.to_list()
    package = ctx.label.package + "/plugins/"
    added = package + "nested/__init__.py"
    suppressed = package + "__init__.py"
    return [AnalysisTestResultInfo(
        success = ((added in expected) == ctx.attr.expect_nested and
                   suppressed not in expected and sorted(merged) == sorted(expected)),
        message = "Expected {} after merging Python and Swift data, got {}".format(expected, merged),
    )]

merged_initializers_test = rule(
    implementation = _merged_initializers_impl,
    analysis_test = True,
    attrs = {
        "binary": attr.label(aspects = [runfiles_groups_identity_aspect]),
        "expect_nested": attr.bool(),
    },
)

def _separate_runfiles_views_impl(ctx):
    # A packager may need to discard a masked path in one view while keeping
    # the other view's Python initializer supplier. A premerged tree loses
    # that distinction, even if the union of files is correct.
    info = ctx.attr.binary[RunfilesGroupIdentityInfo]
    resolved = packager.finalize(ctx, info, packager.IDENTITY_OPS, aspect_hints = [])
    pieces = {g.name: [handle for _, handle in g.pieces.to_list()] for g in resolved.groups}
    missing = []
    if ctx.attr.forwarded.label not in pieces:
        missing.append(ctx.attr.forwarded.label)
    for dep in ctx.attr.children:
        views = pieces.get(dep.label, [])
        if dep[DefaultInfo].default_runfiles not in views or dep[DefaultInfo].data_runfiles not in views:
            missing.append(dep.label)
    return [AnalysisTestResultInfo(
        success = not missing,
        message = "Expected forwarded groups and separate default and data runfiles, missing for {}".format(missing),
    )]

separate_runfiles_views_test = rule(
    implementation = _separate_runfiles_views_impl,
    analysis_test = True,
    attrs = {
        "binary": attr.label(aspects = [runfiles_groups_identity_aspect]),
        "children": attr.label_list(),
        "forwarded": attr.label(allow_single_file = True),
    },
)
