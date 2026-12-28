load(":providers.bzl", "ClassificationInfo")

RANKS = ["domain", "phylum", "class", "order", "family", "genus", "species"]

def _abundance_table_impl(ctx):
    infos = [src[ClassificationInfo] for src in ctx.attr.srcs]

    # Samples classified against different references can't be compared:
    # the same reads would get different taxa. Fail before running anything.
    databases = {}
    for src, info in zip(ctx.attr.srcs, infos):
        databases.setdefault(info.database, []).append(str(src.label))
    if len(databases) > 1:
        fail("%s: srcs were classified against different databases:\n%s" % (
            ctx.label,
            "\n".join(["  %r: %s" % (db, ", ".join(labels)) for db, labels in sorted(databases.items())]),
        ))

    seen = {}
    for src, info in zip(ctx.attr.srcs, infos):
        if info.sample in seen:
            fail("%s: sample %r appears twice, in %s and %s. Sample names become column headers and must be unique." % (
                ctx.label,
                info.sample,
                seen[info.sample],
                src.label,
            ))
        seen[info.sample] = str(src.label)

    # The databases match, so the ranks files do too. Anything else means a
    # rule built ClassificationInfo by hand and left ranks off some inputs.
    ranked = [str(src.label) for src, info in zip(ctx.attr.srcs, infos) if info.ranks]
    if ranked and len(ranked) != len(infos):
        fail("%s: only some srcs carry a ranks file (%s). All of them must, or none." % (ctx.label, ", ".join(ranked)))
    ranks = infos[0].ranks

    out = ctx.actions.declare_file(ctx.label.name + ".tsv")
    args = ctx.actions.args()
    args.add("--rank", ctx.attr.rank)
    if ctx.attr.relative:
        args.add("--relative")
    args.add("--output", out)
    if ranks:
        args.add("--ranks", ranks)
    for info in infos:
        args.add_all("--sample", [info.sample, info.assignments])
    ctx.actions.run(
        inputs = [info.assignments for info in infos] + ([ranks] if ranks else []),
        outputs = [out],
        executable = ctx.executable._tool,
        arguments = [args],
        mnemonic = "AbundanceTable",
        progress_message = "Building %s-level abundance table for %d samples" % (ctx.attr.rank, len(infos)),
    )
    return [DefaultInfo(files = depset([out]))]

abundance_table = rule(
    implementation = _abundance_table_impl,
    doc = """Combines per-sample classifications into a taxa-by-samples table.

Writes `<name>.tsv`: a `taxon` column, then one column per sample in
`srcs` order. Cells are read counts, or proportions with `relative = True`.
Rows are lineages cut to `rank`, plus `unclassified`, plus
`<lineage>;unresolved` rows for reads classified only above `rank`, so
each column sums to the sample's read count.

When the inputs carry a ranks file, a lineage is cut at the level that
has that rank, wherever it sits. Otherwise it is cut by position.

Fails at analysis time if `srcs` were classified against different
databases, or if two inputs share a sample name.""",
    attrs = {
        "srcs": attr.label_list(
            providers = [ClassificationInfo],
            mandatory = True,
            allow_empty = False,
            doc = "Per-sample classifications, e.g. classify_16s targets.",
        ),
        "rank": attr.string(
            default = "species",
            values = RANKS,
            doc = "Rank to collapse to.",
        ),
        "relative": attr.bool(
            default = False,
            doc = "Write per-sample proportions instead of read counts.",
        ),
        "_tool": attr.label(
            default = "//bio/private:abundance_table_tool",
            executable = True,
            cfg = "exec",
        ),
    },
)
