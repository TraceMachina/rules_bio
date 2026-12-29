"""microbiome_16s_pipeline: the whole 16S workflow from one call."""

load(":abundance_table.bzl", "RANKS", "abundance_table")
load(":classify_16s.bzl", "classify_16s")
load(":fastq_qc.bzl", "fastq_qc")
load(":trim_reads.bzl", "trim_reads")

_EXTENSIONS = [".fastq", ".fq"]

def _sample_name(macro_name, label):
    """The file name without its directory or FASTQ extension."""
    base = label.name.rsplit("/", 1)[-1]
    for extension in _EXTENSIONS:
        if base.endswith(extension):
            return base[:-len(extension)]
    fail("%s: sample %s must end in %s" % (macro_name, label, " or ".join(_EXTENSIONS)))

def _impl(
        name,
        visibility,
        samples,
        db,
        platform,
        rank,
        relative,
        forward_primer,
        reverse_primer,
        require_both_primers,
        max_primer_errors,
        primer_search_window,
        min_quality,
        min_length,
        max_length,
        min_identity,
        min_coverage):
    if not samples:
        fail("%s: samples is empty. If it comes from glob(), check the pattern." % name)

    # Sample names become target names and the table's column headers, so
    # two files with the same name in different directories would collide.
    seen = {}
    for label in samples:
        sample = _sample_name(name, label)
        if sample in seen:
            fail("%s: %s and %s are both sample %r. Sample names come from file names and must be unique." % (name, seen[sample], label, sample))
        seen[sample] = label

    taxa = []
    for sample, label in seen.items():
        prefix = "%s_%s" % (name, sample)
        fastq_qc(
            name = prefix + "_qc",
            fastq = label,
            sample = sample,
            platform = platform,
            visibility = visibility,
        )
        trim_reads(
            name = prefix + "_trimmed",
            src = prefix + "_qc",
            forward_primer = forward_primer,
            reverse_primer = reverse_primer,
            require_both_primers = require_both_primers,
            max_primer_errors = max_primer_errors,
            primer_search_window = primer_search_window,
            min_quality = min_quality,
            min_length = min_length,
            max_length = max_length,
            visibility = visibility,
        )
        classify_16s(
            name = prefix + "_taxa",
            src = prefix + "_trimmed",
            database = db,
            min_identity = min_identity,
            min_coverage = min_coverage,
            visibility = visibility,
        )
        taxa.append(prefix + "_taxa")

    abundance_table(
        name = name,
        srcs = taxa,
        rank = rank,
        relative = relative,
        visibility = visibility,
    )

microbiome_16s_pipeline = macro(
    implementation = _impl,
    doc = """Runs the 16S workflow on a set of samples and builds one abundance table.

For each FASTQ file in `samples` it creates three targets. The sample
name is the file name without its directory or extension:

| Target | Rule | Output |
|---|---|---|
| `<name>_<sample>_qc` | `fastq_qc` | QC report on the raw reads |
| `<name>_<sample>_trimmed` | `trim_reads` | Trimmed reads |
| `<name>_<sample>_taxa` | `classify_16s` | Per-read taxa |

`<name>` itself is an `abundance_table` across all samples, with one
column per sample in `samples` order.

Every sample gets the same platform, primers and thresholds. The
trimming and classification attributes mean what they mean on
`trim_reads` and `classify_16s`, and left unset they take those rules'
per-platform defaults.""",
    attrs = {
        "samples": attr.label_list(
            mandatory = True,
            allow_files = _EXTENSIONS,
            configurable = False,
            doc = "FASTQ files, one per sample, e.g. glob([\"reads/*.fastq\"]). File names must be unique.",
        ),
        "db": attr.label(
            mandatory = True,
            configurable = False,
            doc = "Reference database: a target providing TaxonomyDbInfo.",
        ),
        "platform": attr.string(
            mandatory = True,
            values = ["illumina", "nanopore"],
            configurable = False,
            doc = "Sequencing platform of every sample.",
        ),
        "rank": attr.string(default = "species", values = RANKS, configurable = False, doc = "Rank of the table's rows."),
        "relative": attr.bool(default = False, configurable = False, doc = "Proportions instead of read counts."),
        "forward_primer": attr.string(configurable = False, doc = "Passed to trim_reads."),
        "reverse_primer": attr.string(configurable = False, doc = "Passed to trim_reads."),
        "require_both_primers": attr.bool(default = True, configurable = False, doc = "Passed to trim_reads."),
        "max_primer_errors": attr.int(default = -1, configurable = False, doc = "Passed to trim_reads. -1 for the platform default."),
        "primer_search_window": attr.int(default = -1, configurable = False, doc = "Passed to trim_reads. -1 for the platform default."),
        "min_quality": attr.int(default = -1, configurable = False, doc = "Passed to trim_reads. -1 for the platform default."),
        "min_length": attr.int(default = -1, configurable = False, doc = "Passed to trim_reads. -1 for the platform default."),
        "max_length": attr.int(default = -1, configurable = False, doc = "Passed to trim_reads. -1 for the platform default."),
        "min_identity": attr.string(configurable = False, doc = "Passed to classify_16s. Empty for the platform default."),
        "min_coverage": attr.string(default = "0.8", configurable = False, doc = "Passed to classify_16s."),
    },
)
