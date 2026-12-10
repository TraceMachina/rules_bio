_BUILD = """\
load("{defs}", "fastq_reads")

fastq_reads(
    name = "reads",
    fastq = "{filename}",
    sample = "{sample}",
    platform = "{platform}",
    visibility = ["//visibility:public"],
)
"""

def _sra_fastq_impl(rctx):
    filename = rctx.attr.accession + (".fastq.gz" if rctx.attr.gzipped else ".fastq")
    rctx.download(
        url = rctx.attr.urls,
        output = filename,
        sha256 = rctx.attr.sha256,
    )
    rctx.file("BUILD.bazel", _BUILD.format(
        defs = str(Label("//bio:defs.bzl")),
        filename = filename,
        sample = rctx.attr.sample or rctx.attr.accession,
        platform = rctx.attr.platform,
    ))

sra_fastq = repository_rule(
    implementation = _sra_fastq_impl,
    doc = """Fetches one SRA run's FASTQ, pinned by sha256.

The generated repository has a single target, `:reads`, that provides
FastqInfo.""",
    attrs = {
        "accession": attr.string(mandatory = True, doc = "SRA run accession, e.g. 'SRR37290071'."),
        "urls": attr.string_list(mandatory = True, doc = "Download URLs for the FASTQ, tried in order."),
        "sha256": attr.string(mandatory = True, doc = "SHA-256 of the downloaded file."),
        "platform": attr.string(mandatory = True, values = ["illumina", "nanopore"]),
        "sample": attr.string(doc = "Sample name; defaults to the accession."),
        "gzipped": attr.bool(default = True, doc = "Whether the download is gzipped FASTQ."),
    },
)
