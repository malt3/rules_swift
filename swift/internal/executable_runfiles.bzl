"""Runfiles group hints for Swift executables."""

load("@rules_runfiles_group//runfiles_group:describe.bzl", "describe")

def _has_content(runfiles):
    return runfiles and (runfiles.files or runfiles.symlinks or runfiles.root_symlinks or runfiles.empty_filenames)

def _same_links(a, b):
    if a == b:
        return True
    left = [(link.path, link.target_file) for link in a.to_list()]
    right = [(link.path, link.target_file) for link in b.to_list()]
    if left == right:
        return True

    # Reordering can change the winner only for a repeated destination.
    links = dict(left)
    return len(links) == len(left) and len(left) == len(right) and links == dict(right)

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

def _same_runfiles(a, b, probe):
    # Some rules (e.g. py_binary) construct equivalent trees separately.
    if a == b:
        return True
    if not a or not b or not _same_files(a.files, b.files):
        return False
    if not _same_links(a.symlinks, b.symlinks) or not _same_links(a.root_symlinks, b.root_symlinks):
        return False
    if a.empty_filenames or b.empty_filenames:
        return sorted(a.empty_filenames.to_list()) == sorted(b.empty_filenames.to_list())

    # Python's initializer supplier may be dormant until a later ancestor
    # merges a Python source. Bazel exposes only its result. Compare the two
    # views with a hypothetical link below a file, where no real initializer
    # can exist. This link never enters a group or the actual runfiles.
    return bool(a.merge(probe).empty_filenames) == bool(b.merge(probe).empty_filenames)

def _data(_ctx, dep):
    info = dep[DefaultInfo]
    content = info.data_runfiles if _has_content(info.data_runfiles) else info.files
    if not content:
        return None
    return describe.entry(name = dep.label, content = content)

def _additional_outputs(data, probe):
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
            # Supplemental outputs must not change a forwarded child's own
            # group. Apply the same split to equivalent opaque trees. A
            # projected data tree and its outputs keep one dependency label.
            name = dep.label
            if _same_runfiles(info.data_runfiles, info.default_runfiles, probe):
                name = "rules_swift#outputs/" + str(dep.label)
            entries.append(describe.entry(name = name, content = depset(missing.keys())))
    return entries

def _default_runfiles(_ctx, dep):
    # deps and srcs can publish compile-only files. Collect only runfiles.
    content = dep[DefaultInfo].default_runfiles
    if not _has_content(content):
        return None
    return describe.entry(name = dep.label, content = content)

def _describe(target, ctx):
    executable = target[DefaultInfo].files_to_run.executable

    # Python skips __pycache__ directories. Use a fixed parent for the
    # probe even when the executable itself has that name.
    probe = ctx.runfiles(symlinks = {executable.short_path + "/probe/entry.py": executable})

    def described_data(ctx, dep):
        info = dep[DefaultInfo]
        if _has_content(info.data_runfiles) and _same_runfiles(info.data_runfiles, info.default_runfiles, probe):
            return "forward"
        return _data(ctx, dep)

    entries = [describe.entry(name = target.label, content = depset([executable]))]
    entries.extend(_additional_outputs(ctx.rule.attr.data, probe))

    # collect_default consumes the child's normal groups. collect_data can
    # add a second tree on deps and srcs. Keep it as a separate piece even
    # under the same label: a masked path in one tree must not prevent the
    # packager from reusing the other tree's Python initializer supplier.
    for deps in [ctx.rule.attr.deps, ctx.rule.attr.srcs]:
        for dep in deps:
            info = dep[DefaultInfo]
            if _has_content(info.data_runfiles) and not _same_runfiles(info.data_runfiles, info.default_runfiles, probe):
                entries.append(describe.entry(name = dep.label, content = info.data_runfiles))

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
            describe.merge_from("data", fallback = _data, on_described = described_data),
            describe.merge_from("deps", fallback = _default_runfiles),
            describe.merge_from("srcs", fallback = _default_runfiles),
        ],
    )

swift_executable_runfiles_describer = describe.make_describer_rule(describe = _describe)
