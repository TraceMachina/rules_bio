load("//bio:defs.bzl", "ClassificationInfo")

def _classification_stub_impl(ctx):
    return [
        DefaultInfo(files = depset([ctx.file.assignments])),
        ClassificationInfo(
            assignments = ctx.file.assignments,
            sample = ctx.attr.sample,
            database = ctx.attr.database,
        ),
    ]

classification_stub = rule(
    implementation = _classification_stub_impl,
    doc = "Test-only: wraps a checked-in assignments TSV into ClassificationInfo.",
    attrs = {
        "assignments": attr.label(allow_single_file = [".tsv"], mandatory = True),
        "sample": attr.string(mandatory = True),
        "database": attr.string(mandatory = True),
    },
)

def _classification_dump_impl(ctx):
    info = ctx.attr.src[ClassificationInfo]
    out = ctx.actions.declare_file(ctx.label.name + ".txt")
    ctx.actions.write(out, "sample\t%s\ndatabase\t%s\nassignments\t%s\n" % (
        info.sample,
        info.database,
        info.assignments.short_path,
    ))
    return [DefaultInfo(files = depset([out]))]

classification_dump = rule(
    implementation = _classification_dump_impl,
    doc = "Test-only: writes the fields of a ClassificationInfo to a text file.",
    attrs = {"src": attr.label(providers = [ClassificationInfo], mandatory = True)},
)
