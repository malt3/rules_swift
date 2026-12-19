"""Runfiles group hints for Swift executables."""

load("@rules_runfiles_group//runfiles_group:describe.bzl", "describe")

def _has_content(runfiles):
    return runfiles and (runfiles.files or runfiles.symlinks or runfiles.root_symlinks or runfiles.empty_filenames)

def _data(ctx, dep):
    info = dep[DefaultInfo]
    content = info.files
    if _has_content(info.data_runfiles):
        content = describe.union(ctx, [content, info.data_runfiles]) if content else info.data_runfiles
    if not content:
        return None
    return describe.entry(name = dep.label, content = content)

def _described_data(ctx, dep):
    # Swift data includes files-to-build in addition to the data runfiles tree.
    # Forward the child's default grouping only when it covers that whole edge.
    info = dep[DefaultInfo]
    if info.data_runfiles != info.default_runfiles or not info.data_runfiles:
        return _data(ctx, dep)
    if not info.files:
        return "forward"

    # A nested Swift executable already includes itself. Avoid walking its
    # runtime closure when there are no additional outputs such as dSYMs.
    outputs = info.files.to_list()
    if (OutputGroupInfo in dep and
        hasattr(dep[OutputGroupInfo], "_swift_runtime_dynamic_libraries") and
        outputs == [info.files_to_run.executable]):
        return "forward"

    runtime_files = {f: True for f in info.data_runfiles.files.to_list()}
    for output in outputs:
        if output not in runtime_files:
            return _data(ctx, dep)
    return "forward"

def _non_data(_ctx, dep):
    # collect_data and collect_default merge these runfiles from deps and srcs.
    # Their files-to-build can include modules, archives, and source files.
    info = dep[DefaultInfo]
    content = info.default_runfiles
    if info.data_runfiles != content and _has_content(info.data_runfiles):
        content = info.data_runfiles.merge(content) if content else info.data_runfiles
    if not _has_content(content):
        return None
    return describe.entry(name = dep.label, content = content)

def _described_non_data(ctx, dep):
    # Keep the child's own groups unless collect_data adds a separate tree
    # that its default runfiles description cannot account for.
    info = dep[DefaultInfo]
    if info.data_runfiles == info.default_runfiles or not _has_content(info.data_runfiles):
        return "forward"
    return _non_data(ctx, dep)

def _describe(target, _ctx):
    executable = target[DefaultInfo].files_to_run.executable
    entries = [describe.entry(name = target.label, content = depset([executable]))]
    libraries = target[OutputGroupInfo]._swift_runtime_dynamic_libraries
    if libraries:
        entries.append(describe.entry(
            name = "rules_swift#dynamic_libraries",
            content = libraries,
            rank = describe.RANK_SHARED_DEPS,
        ))
    return describe.node(
        add = entries,
        executable_group = target.label,
        merge_from = [
            # A data edge consumes files-to-build and data_runfiles even when
            # the child describes a different default runfiles tree.
            describe.merge_from("data", fallback = _data, on_described = _described_data),
            describe.merge_from("deps", fallback = _non_data, on_described = _described_non_data),
            describe.merge_from("srcs", fallback = _non_data, on_described = _described_non_data),
        ],
    )

swift_executable_runfiles_describer = describe.make_describer_rule(describe = _describe)
