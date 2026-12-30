# Values are inserted with repr(), so they are always valid, escaped
# Starlark string literals whatever characters they contain.
_BUILD = """\
load({defs}, "fastq_reads")

fastq_reads(
    name = "reads",
    fastq = {filename},
    sample = {sample},
    platform = {platform},
    visibility = ["//visibility:public"],
)
"""

_HEX = "0123456789abcdef"
_ACCESSION_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-"

def _check(rctx):
    """Fails the fetch on inputs that would weaken the hash pin."""
    where = "sra_fastq(name = %r)" % getattr(rctx, "original_name", rctx.attr.name)
    sha256 = rctx.attr.sha256.lower()
    if not sha256:
        fail("%s: sha256 must not be empty. An empty hash would skip verification." % where)
    if len(sha256) != 64 or [c for c in sha256.elems() if c not in _HEX.elems()]:
        fail("%s: sha256 must be 64 hex characters, got %r" % (where, rctx.attr.sha256))
    if not rctx.attr.urls or [u for u in rctx.attr.urls if not u]:
        fail("%s: urls must list at least one non-empty URL" % where)
    accession = rctx.attr.accession
    if not accession or [c for c in accession.elems() if c not in _ACCESSION_CHARS.elems()]:
        fail("%s: accession must be non-empty and use only letters, digits, '.', '_' or '-', got %r" % (where, accession))
    return sha256

def _sra_fastq_impl(rctx):
    sha256 = _check(rctx)
    filename = rctx.attr.accession + (".fastq.gz" if rctx.attr.gzipped else ".fastq")
    rctx.download(
        url = rctx.attr.urls,
        output = filename,
        sha256 = sha256,
    )
    rctx.file("BUILD.bazel", _BUILD.format(
        defs = repr(str(Label("//bio:defs.bzl"))),
        filename = repr(filename),
        sample = repr(rctx.attr.sample or rctx.attr.accession),
        platform = repr(rctx.attr.platform),
    ))

sra_fastq = repository_rule(
    implementation = _sra_fastq_impl,
    doc = """Fetches one SRA run's FASTQ, pinned by sha256.

The generated repository has a single target, `:reads`, that provides
FastqInfo. The fetch fails if `sha256` is empty or malformed, so the pin
can't be silently skipped.""",
    attrs = {
        "accession": attr.string(mandatory = True, doc = "SRA run accession, e.g. 'SRR37290071'."),
        "urls": attr.string_list(mandatory = True, doc = "Download URLs for the FASTQ, tried in order."),
        "sha256": attr.string(mandatory = True, doc = "SHA-256 of the downloaded file, 64 hex characters. Required and never empty."),
        "platform": attr.string(mandatory = True, values = ["illumina", "nanopore"]),
        "sample": attr.string(doc = "Sample name; defaults to the accession."),
        "gzipped": attr.bool(default = True, doc = "Whether the download is gzipped FASTQ."),
    },
)
