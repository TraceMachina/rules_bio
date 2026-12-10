load(":providers.bzl", "FastqInfo")

# Defaults per sequencing platform. Illumina reads are short and accurate,
# and start at or near the primer. Nanopore reads are long, error-prone,
# and carry adapter and barcode sequence before the primer.
PLATFORM_DEFAULTS = {
    "illumina": struct(
        max_primer_errors = 2,
        primer_search_window = 10,
        min_quality = 20,
        min_length = 100,
        max_length = 0,
    ),
    "nanopore": struct(
        max_primer_errors = 4,
        primer_search_window = 150,
        min_quality = 10,
        min_length = 1000,
        max_length = 2000,
    ),
}

_IUPAC = "ACGTURYSWKMBDHVN"

def _check_primer(ctx, attr):
    primer = getattr(ctx.attr, attr)
    for base in primer.upper().elems():
        if base not in _IUPAC.elems():
            fail("%s: %s has invalid base %r; use A, C, G, T or IUPAC codes" % (ctx.label, attr, base))

def _pick(ctx, defaults, attr):
    value = getattr(ctx.attr, attr)
    return getattr(defaults, attr) if value < 0 else value

def _trim_reads_impl(ctx):
    _check_primer(ctx, "forward_primer")
    _check_primer(ctx, "reverse_primer")
    info = ctx.attr.src[FastqInfo]
    defaults = PLATFORM_DEFAULTS[info.platform]
    out = ctx.actions.declare_file(ctx.label.name + ".fastq")
    report = ctx.actions.declare_file(ctx.label.name + "_trim_report.txt")

    args = ctx.actions.args()
    args.add("--input", info.reads)
    args.add("--output", out)
    args.add("--report", report)
    args.add("--forward_primer", ctx.attr.forward_primer)
    args.add("--reverse_primer", ctx.attr.reverse_primer)
    args.add("--require_both_primers", "true" if ctx.attr.require_both_primers else "false")
    for attr in ["max_primer_errors", "primer_search_window", "min_quality", "min_length", "max_length"]:
        args.add("--" + attr, str(_pick(ctx, defaults, attr)))

    ctx.actions.run(
        inputs = [info.reads],
        outputs = [out, report],
        executable = ctx.executable._tool,
        arguments = [args],
        mnemonic = "TrimReads",
        progress_message = "Trimming primers and low-quality ends from %s" % info.sample,
    )
    return [
        DefaultInfo(files = depset([out])),
        OutputGroupInfo(report = depset([report])),
        FastqInfo(reads = out, sample = info.sample, platform = info.platform),
    ]

trim_reads = rule(
    implementation = _trim_reads_impl,
    doc = """Removes PCR primers and low-quality bases from one sample's reads.

Consumes `FastqInfo` and emits a new `FastqInfo` for the trimmed reads,
keeping `sample` and `platform`. The default output is `<name>.fastq`.
Read counts (in, dropped for each reason, out) are in the `report`
output group as `<name>_trim_report.txt`.

Integer attributes left at -1 take a default for the input's platform:

| Attribute | illumina | nanopore |
|---|---|---|
| `max_primer_errors` | 2 | 4 |
| `primer_search_window` | 10 | 150 |
| `min_quality` | 20 | 10 |
| `min_length` | 100 | 1000 |
| `max_length` | 0 (no limit) | 2000 |
""",
    attrs = {
        "src": attr.label(
            providers = [FastqInfo],
            mandatory = True,
            doc = "Any target providing FastqInfo, e.g. fastq_qc or fastq_reads.",
        ),
        "forward_primer": attr.string(
            doc = "Forward primer, 5' to 3'. IUPAC degenerate bases allowed. Searched near the read's 5' end.",
        ),
        "reverse_primer": attr.string(
            doc = "Reverse primer, 5' to 3', as ordered. Its reverse complement is searched near the read's 3' end.",
        ),
        "require_both_primers": attr.bool(
            default = True,
            doc = "If False, keep reads where at least one supplied primer is found, e.g. partial nanopore reads or Illumina reads shorter than the amplicon.",
        ),
        "max_primer_errors": attr.int(
            default = -1,
            doc = "Edits (mismatches, insertions, deletions) allowed when matching each primer.",
        ),
        "primer_search_window": attr.int(
            default = -1,
            doc = "Extra bases beyond the primer length to search at each end, for adapters or spacers.",
        ),
        "min_quality": attr.int(
            default = -1,
            doc = "Phred cutoff for trimming low-quality bases from both ends. 0 disables.",
        ),
        "min_length": attr.int(default = -1, doc = "Drop reads shorter than this after trimming."),
        "max_length": attr.int(default = -1, doc = "Drop reads longer than this after trimming. 0 means no limit."),
        "_tool": attr.label(
            default = "//bio/private:trim_reads_tool",
            executable = True,
            cfg = "exec",
        ),
    },
)
