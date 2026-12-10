load(":fastq_files.bzl", "FASTQ_EXTENSIONS")
load(":providers.bzl", "FastqInfo")

def _fastq_reads_impl(ctx):
    return [
        DefaultInfo(files = depset([ctx.file.fastq])),
        FastqInfo(
            reads = ctx.file.fastq,
            sample = ctx.attr.sample or ctx.label.name,
            platform = ctx.attr.platform,
        ),
    ]

fastq_reads = rule(
    implementation = _fastq_reads_impl,
    doc = "Wraps a FASTQ file into FastqInfo without running anything.",
    attrs = {
        "fastq": attr.label(allow_single_file = FASTQ_EXTENSIONS, mandatory = True),
        "sample": attr.string(doc = "Sample name; defaults to the target name."),
        "platform": attr.string(
            default = "illumina",
            values = ["illumina", "nanopore"],
        ),
    },
)
