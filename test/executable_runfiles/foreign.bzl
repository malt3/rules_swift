"""Described dependencies with distinct or matching runfiles trees."""

load("@rules_runfiles_group//runfiles_group:describe.bzl", "describe")
load("//swift:providers.bzl", "SwiftInfo")

def _describe(target, _ctx):
    return describe.node(add = [describe.entry(
        name = target.label,
        content = target[DefaultInfo].default_runfiles,
    )])

foreign_describer = describe.make_describer_rule(describe = _describe)

def _impl(ctx):
    ctx.actions.write(
        ctx.outputs.payload,
        "@main struct Generated { static func main() {} }\n" if ctx.outputs.payload.extension == "swift" else "foreign output\n",
    )
    ctx.actions.write(ctx.outputs.runtime, "foreign data\n")
    aliases = {ctx.label.name + "-alias": ctx.outputs.runtime}
    if ctx.attr.reverse_aliases:
        aliases[ctx.label.name + "-second"] = ctx.outputs.runtime
    files = [] if ctx.attr.reverse_aliases else [ctx.outputs.runtime]
    runtime = ctx.runfiles(
        files = files,
        root_symlinks = {ctx.label.name + "-root-alias": ctx.outputs.runtime},
        symlinks = aliases,
    )
    default = runtime
    if ctx.file.default_only:
        default = ctx.runfiles(files = [ctx.file.default_only])
    elif ctx.attr.reverse_aliases:
        default = ctx.runfiles(
            files = files,
            root_symlinks = runtime.root_symlinks,
            symlinks = dict(reversed(aliases.items())),
        )
    return [
        SwiftInfo(),
        DefaultInfo(
            files = depset([ctx.outputs.payload]),
            data_runfiles = runtime,
            default_runfiles = default,
        ),
    ]

foreign_data = rule(
    implementation = _impl,
    attrs = {
        "payload": attr.output(mandatory = True),
        "runtime": attr.output(mandatory = True),
        "reverse_aliases": attr.bool(),
        "default_only": attr.label(allow_single_file = True),
        "_aspect_rule_hints": attr.label_list(default = [Label(":foreign_describer")]),
    },
)

def _describe_bundle(_target, ctx):
    return describe.node(add = [
        describe.entry(name = src.label, content = src[DefaultInfo].files)
        for src in ctx.rule.attr.srcs
    ])

bundle_describer = describe.make_describer_rule(describe = _describe_bundle)

def _bundle_impl(ctx):
    # Independent files may arrive in different orders in the two trees.
    return [SwiftInfo(), DefaultInfo(
        files = depset(ctx.files.srcs + ctx.files.extra_outputs),
        default_runfiles = ctx.runfiles(files = ctx.files.srcs),
        data_runfiles = ctx.runfiles(files = ctx.files.data or reversed(ctx.files.srcs)),
    )]

foreign_bundle = rule(
    implementation = _bundle_impl,
    attrs = {
        "srcs": attr.label_list(allow_files = True),
        "data": attr.label_list(allow_files = True),
        "extra_outputs": attr.label_list(allow_files = True),
        "_aspect_rule_hints": attr.label_list(default = [Label(":bundle_describer")]),
    },
)

def _python_views_impl(ctx):
    child = ctx.attr.child[DefaultInfo]
    tree = child.data_runfiles

    # Materialize every initializer. The two views now have the same files,
    # links and empty filenames. Only one can synthesize more initializers.
    supplied = tree.merge(ctx.runfiles(symlinks = {
        path: ctx.file.initializer
        for path in tree.empty_filenames.to_list()
    }))
    plain = ctx.runfiles(
        transitive_files = supplied.files,
        symlinks = supplied.symlinks,
        root_symlinks = supplied.root_symlinks,
    )
    return [DefaultInfo(
        files = child.files,
        data_runfiles = supplied if ctx.attr.supply_data else plain,
        default_runfiles = plain if ctx.attr.supply_data else supplied,
    )]

python_views = rule(
    implementation = _python_views_impl,
    attrs = {
        "child": attr.label(),
        "initializer": attr.label(allow_single_file = True),
        "supply_data": attr.bool(),
        "_aspect_rule_hints": attr.label_list(default = [Label(":foreign_describer")]),
    },
)
