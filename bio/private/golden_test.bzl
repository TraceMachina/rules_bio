def _golden_output_test_impl(ctx):
    actual_files = ctx.attr.actual[DefaultInfo].files.to_list()
    if len(actual_files) != 1:
        fail("golden_output_test: 'actual' must produce exactly one file, got %d" % len(actual_files))
    actual = actual_files[0]
    expected = ctx.file.expected

    script = ctx.actions.declare_file(ctx.label.name + ".sh")
    ctx.actions.write(
        output = script,
        is_executable = True,
        content = """#!/bin/bash
set -euo pipefail
if diff -u "{expected}" "{actual}"; then
  echo "PASS: {actual} matches {expected}"
else
  echo "FAIL: output differs from golden file (see diff above)"
  exit 1
fi
""".format(actual = actual.short_path, expected = expected.short_path),
    )

    return [DefaultInfo(
        executable = script,
        runfiles = ctx.runfiles(files = [actual, expected]),
    )]

golden_output_test = rule(
    implementation = _golden_output_test_impl,
    test = True,
    attrs = {
        "actual": attr.label(mandatory = True, doc = "Target whose single output is checked."),
        "expected": attr.label(allow_single_file = True, mandatory = True, doc = "The known-good file."),
    },
)
