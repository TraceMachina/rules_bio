load(":providers.bzl", "ClassificationInfo", "FastqInfo", "TaxonomyDbInfo")

MINIMAP2 = "//bio/toolchains:minimap2_toolchain_type"

_THREADS = 4

# Per-platform settings. Illumina reads are short and accurate; Nanopore
# reads are long and noisier, so they get minimap2's ONT preset and a lower
# identity floor.
#
# minimap2 ignores seeds (minimizers) that occur in too many references.
# The short-read preset fixes that limit at 1,000, with one retry at 5,000.
# A reference database holds thousands of near-identical sequences for
# well-studied organisms, so every seed of a read from one of them is over
# the limit and the read gets no alignment at all. 10,000 recovers those
# reads on SILVA at about twice the run time. The Nanopore preset works
# its limit out from the index, so it is left alone (0).
PLATFORM_DEFAULTS = {
    "illumina": struct(preset = "sr", min_identity = "0.97", max_seed_occurrences = 10000),
    "nanopore": struct(preset = "map-ont", min_identity = "0.90", max_seed_occurrences = 0),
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
    reference = db.index if db.index else db.sequences
    max_secondary = ctx.attr.max_secondary
    if max_secondary < 1:
        fail("%s: max_secondary must be at least 1, got %d" % (ctx.label, max_secondary))

    max_seed_occurrences = ctx.attr.max_seed_occurrences
    if max_seed_occurrences < -1:
        fail("%s: max_seed_occurrences must be -1 (platform default), 0 (minimap2's own limit) or positive, got %d" % (ctx.label, max_seed_occurrences))
    if max_seed_occurrences == -1:
        max_seed_occurrences = defaults.max_seed_occurrences

    def minimap2_action(out, base_level, mnemonic, progress):
        args = ctx.actions.args()
        args.add_all(["-x", defaults.preset])
        if max_seed_occurrences:
            args.add_all(["-f", str(max_seed_occurrences)])  # after -x, which sets its own
        if base_level:
            args.add("-c")  # base-level alignment, so identity and AS are exact
        args.add_all([
            "--secondary=yes",
            "-N",
            str(max_secondary),  # keep enough secondaries to find tied references
            "-t",
            str(_THREADS),
            "-o",
            out,
            reference,
            reads.reads,
        ])
        ctx.actions.run(
            inputs = [reference, reads.reads],
            outputs = [out],
            executable = minimap2.executable,
            tools = [minimap2.files_to_run],
            arguments = [args],
            mnemonic = mnemonic,
            progress_message = "%s %s to %s %s" % (progress, reads.sample, db.name, db.version),
            resource_set = _resources,
        )

    paf = ctx.actions.declare_file(ctx.label.name + ".paf")
    minimap2_action(paf, True, "Minimap2Align", "Aligning")

    # minimap2 applies the -N cap to chains, before base-level alignment,
    # and then drops aligned hits that score too low. So a read can lose
    # candidates to the cap and still show fewer than -N secondaries in the
    # alignments above. Running the same mapping without -c writes the
    # chains as they were right after the cap, which is the only place a
    # reached cap can be seen reliably.
    chains = ctx.actions.declare_file(ctx.label.name + "_chains.paf")
    minimap2_action(chains, False, "Minimap2Chain", "Counting candidate references for")

    # 2. Assign taxa from the alignments.
    assignments = ctx.actions.declare_file(ctx.label.name + "_assignments.tsv")
    assign = ctx.actions.args()
    assign.add("--reads", reads.reads)
    assign.add("--paf", paf)
    assign.add("--chains", chains)
    assign.add("--max_secondary", str(max_secondary))
    assign.add("--taxonomy", db.taxonomy)
    assign.add("--output", assignments)
    assign.add("--min_identity", min_identity)
    assign.add("--min_coverage", min_coverage)
    ctx.actions.run(
        inputs = [reads.reads, paf, chains, db.taxonomy],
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
        ),
    ]

classify_16s = rule(
    implementation = _classify_16s_impl,
    doc = """Assigns a taxon to every read by aligning it to a 16S reference database.

Reads are aligned with minimap2 from the toolchain (`-x sr` for Illumina,
`-x map-ont` for Nanopore). Each read gets the lowest common ancestor of
its best-scoring references that pass `min_identity` and `min_coverage`.
Reads with no such hit are unclassified.

minimap2 keeps at most `max_secondary` secondary alignments per read. A
read that reaches that cap may have lost references tied with its best
hit, so it is never called at species: its taxon stops at genus.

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
        "max_secondary": attr.int(
            default = 500,
            doc = "Most secondary alignments minimap2 keeps per read (its -N). A read that reaches it may have lost tied references, so it is reported at genus at most. Raise it for databases with many identical sequences.",
        ),
        "max_seed_occurrences": attr.int(
            default = -1,
            doc = "Seeds found in more references than this are ignored by minimap2 (its -f). Too low, and reads from organisms with thousands of near-identical references get no alignment. Higher is slower. -1 picks the platform default: 10000 for Illumina, minimap2's own index-based limit for Nanopore. 0 always leaves it to minimap2.",
        ),
        "_assign": attr.label(
            default = "//bio/private:classify_16s_tool",
            executable = True,
            cfg = "exec",
        ),
    },
    toolchains = [MINIMAP2],
)
