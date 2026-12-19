"""Runfiles group hints for Swift executables."""

load("@rules_runfiles_group//runfiles_group:describe.bzl", "describe")

def _has_content(runfiles):
    return runfiles and (runfiles.files or runfiles.symlinks or runfiles.root_symlinks or runfiles.empty_filenames)

def _links(links):
    return [(link.path, link.target_file) for link in links.to_list()]

def _same_files(a, b):
    if a == b:
        return True
    left = a.to_list()
    right = b.to_list()
    if left == right:
        return True
    if len(left) != len(right):
        return False

    # Independent files can arrive in different orders. Retain the edge's
    # order for tree artifacts or competing claims on one destination.
    by_path = {f.short_path: f for f in left if not f.is_directory}
    if len(by_path) != len(left):
        return False
    for f in right:
        if by_path.get(f.short_path) != f:
            return False
    return True

def _same_runfiles(a, b):
    # Some rules (e.g. py_binary) construct equivalent trees separately.
    # Keep link order significant in case two targets claim the same path.
    return a == b or (a and b and
                      _same_files(a.files, b.files) and
                      a.empty_filenames.to_list() == b.empty_filenames.to_list() and
                      _links(a.symlinks) == _links(b.symlinks) and
                      _links(a.root_symlinks) == _links(b.root_symlinks))

def _data(_ctx, dep):
    info = dep[DefaultInfo]
    content = info.data_runfiles if _has_content(info.data_runfiles) else info.files
    if not content:
        return None
    return describe.entry(name = dep.label, content = content)

def _described_data(ctx, dep):
    info = dep[DefaultInfo]
    if _has_content(info.data_runfiles) and _same_runfiles(info.data_runfiles, info.default_runfiles):
        return "forward"
    return _data(ctx, dep)

def _additional_outputs(data):
    # Swift also ships files-to-build. The edge callback can forward or
    # replace, so supplement the runtime tree here without regrouping it.
    entries = []
    for dep in data:
        info = dep[DefaultInfo]
        if not info.files or not _has_content(info.data_runfiles):
            # _data already owns the outputs when there is no runtime tree.
            continue

        outputs = info.files.to_list()
        if (OutputGroupInfo in dep and
            hasattr(dep[OutputGroupInfo], "_swift_runtime_dynamic_libraries") and
            info.data_runfiles == info.default_runfiles and
            outputs == [info.files_to_run.executable]):
            # Avoid scanning a nested Swift executable's runtime closure.
            continue

        missing = {output: True for output in outputs}
        for file in info.data_runfiles.files.to_list():
            missing.pop(file, None)
            if not missing:
                break
        if missing:
            entries.append(describe.entry(name = dep.label, content = depset(missing.keys())))
    return entries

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
    if not _has_content(info.data_runfiles) or _same_runfiles(info.data_runfiles, info.default_runfiles):
        return "forward"
    return _non_data(ctx, dep)

def _describe(target, ctx):
    executable = target[DefaultInfo].files_to_run.executable
    entries = [describe.entry(name = target.label, content = depset([executable]))]
    entries.extend(_additional_outputs(ctx.rule.attr.data))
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
