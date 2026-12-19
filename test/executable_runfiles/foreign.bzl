"""A described dependency with distinct default and data runfiles."""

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
    return [
        SwiftInfo(),
        DefaultInfo(
            files = depset([ctx.outputs.payload]),
            data_runfiles = ctx.runfiles(
                files = [ctx.outputs.runtime],
                root_symlinks = {ctx.label.name + "-root-alias": ctx.outputs.runtime},
                symlinks = {ctx.label.name + "-alias": ctx.outputs.runtime},
            ),
            default_runfiles = ctx.runfiles(files = [ctx.file.default_only]),
        ),
    ]

foreign_data = rule(
    implementation = _impl,
    attrs = {
        "payload": attr.output(mandatory = True),
        "runtime": attr.output(mandatory = True),
        "default_only": attr.label(allow_single_file = True),
        "_aspect_rule_hints": attr.label_list(default = [Label(":foreign_describer")]),
    },
)
