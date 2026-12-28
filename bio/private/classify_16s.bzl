load(":providers.bzl", "ClassificationInfo", "FastqInfo", "TaxonomyDbInfo")

MINIMAP2 = "//bio/toolchains:minimap2_toolchain_type"

_THREADS = 4

# Per-platform settings. Illumina reads are short and accurate; Nanopore
# reads are long and noisier, so they get minimap2's ONT preset and a lower
# identity floor.
PLATFORM_DEFAULTS = {
    "illumina": struct(preset = "sr", min_identity = "0.97"),
    "nanopore": struct(preset = "map-ont", min_identity = "0.90"),
}

def _fraction(ctx, attr, value):
    """Validates a string attribute holding a number from 0 to 1."""
    if not value or not value.replace(".", "", 1).isdigit():
        fail("%s: %s must be a number from 0 to 1, got %r" % (ctx.label, attr, value))
    number = float(value)
    if number > 1:
        fail("%s: %s must be a number from 0 to 1, got %r" % (ctx.label, attr, value))
    return value

def _resources(_os, _inputs):
    return {"cpu": _THREADS}

def _classify_16s_impl(ctx):
    reads = ctx.attr.src[FastqInfo]
    db = ctx.attr.database[TaxonomyDbInfo]
    defaults = PLATFORM_DEFAULTS[reads.platform]
    min_identity = _fraction(ctx, "min_identity", ctx.attr.min_identity or defaults.min_identity)
    min_coverage = _fraction(ctx, "min_coverage", ctx.attr.min_coverage)
    minimap2 = ctx.toolchains[MINIMAP2]

    # 1. Align. This is the expensive step, kept as its own action so its
    # output is cached separately from the cheap assignment step.
    paf = ctx.actions.declare_file(ctx.label.name + ".paf")
    reference = db.index if db.index else db.sequences
    align = ctx.actions.args()
    align.add_all([
        "-x",
        defaults.preset,
        "-c",  # base-level alignment, so identity and AS are exact
        "--secondary=yes",
        "-N",
        "50",  # keep enough secondaries to find tied references
        "-t",
        str(_THREADS),
        "-o",
        paf,
        reference,
        reads.reads,
    ])
    ctx.actions.run(
        inputs = [reference, reads.reads],
        outputs = [paf],
        executable = minimap2.executable,
        tools = [minimap2.files_to_run],
        arguments = [align],
        mnemonic = "Minimap2Align",
        progress_message = "Aligning %s to %s %s" % (reads.sample, db.name, db.version),
        resource_set = _resources,
    )

    # 2. Assign taxa from the alignments.
    assignments = ctx.actions.declare_file(ctx.label.name + "_assignments.tsv")
    assign = ctx.actions.args()
    assign.add("--reads", reads.reads)
    assign.add("--paf", paf)
    assign.add("--taxonomy", db.taxonomy)
    if db.ranks:
        assign.add("--ranks", db.ranks)
    assign.add("--output", assignments)
    assign.add("--min_identity", min_identity)
    assign.add("--min_coverage", min_coverage)
    ctx.actions.run(
        inputs = [reads.reads, paf, db.taxonomy] + ([db.ranks] if db.ranks else []),
        outputs = [assignments],
        executable = ctx.executable._assign,
        arguments = [assign],
        mnemonic = "Classify16S",
        progress_message = "Assigning taxa to %s" % reads.sample,
    )

    return [
        DefaultInfo(files = depset([assignments])),
        OutputGroupInfo(alignments = depset([paf])),
        ClassificationInfo(
            assignments = assignments,
            sample = reads.sample,
            database = "%s %s" % (db.name, db.version),
            ranks = db.ranks,
        ),
    ]

classify_16s = rule(
    implementation = _classify_16s_impl,
    doc = """Assigns a taxon to every read by aligning it to a 16S reference database.

Reads are aligned with minimap2 from the toolchain (`-x sr` for Illumina,
`-x map-ont` for Nanopore). Each read gets the lowest common ancestor of
its best-scoring references that pass `min_identity` and `min_coverage`.
Reads with no such hit are unclassified.

The rank of each call comes from the database's ranks file when it has
one. Without one, lineages are read by position (domain to species) and a
lineage deeper than seven levels fails the build.

The default output is `<name>_assignments.tsv` in the ClassificationInfo
format. The raw PAF alignments are in the `alignments` output group.
""",
    attrs = {
        "src": attr.label(
            providers = [FastqInfo],
            mandatory = True,
            doc = "Reads to classify, e.g. a trim_reads target.",
        ),
        "database": attr.label(
            providers = [TaxonomyDbInfo],
            mandatory = True,
            doc = "Reference database, e.g. @silva//:138.2 or a taxonomy_db target.",
        ),
        "min_identity": attr.string(
            doc = "Minimum alignment identity, 0 to 1. Defaults to 0.97 for Illumina and 0.90 for Nanopore.",
        ),
        "min_coverage": attr.string(
            default = "0.8",
            doc = "Minimum fraction of the read that must align, 0 to 1.",
        ),
        "_assign": attr.label(
            default = "//bio/private:classify_16s_tool",
            executable = True,
            cfg = "exec",
        ),
    },
    toolchains = [MINIMAP2],
)
