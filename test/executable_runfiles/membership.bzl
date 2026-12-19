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
