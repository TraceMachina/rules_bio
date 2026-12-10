load(":providers.bzl", "TaxonomyDbInfo")

def _silva_taxonomy_db_impl(ctx):
    sequences = ctx.actions.declare_file(ctx.label.name + "/sequences.fasta.gz")
    taxonomy = ctx.actions.declare_file(ctx.label.name + "/taxonomy.tsv")
    ctx.actions.run(
        inputs = [ctx.file.fasta],
        outputs = [sequences, taxonomy],
        executable = ctx.executable._tool,
        arguments = [ctx.file.fasta.path, sequences.path, taxonomy.path],
        mnemonic = "SilvaToTaxonomyDb",
        progress_message = "Splitting SILVA %s into sequences and taxonomy" % ctx.attr.version,
    )
    return [
        DefaultInfo(files = depset([sequences, taxonomy])),
        TaxonomyDbInfo(
            sequences = sequences,
            taxonomy = taxonomy,
            name = "silva",
            version = ctx.attr.version,
            index = None,
        ),
    ]

silva_taxonomy_db = rule(
    implementation = _silva_taxonomy_db_impl,
    doc = """Turns a SILVA FASTA export into a TaxonomyDbInfo.

SILVA puts each sequence's lineage in its FASTA header and stores RNA
bases. This rule splits the export into an ID-only, DNA FASTA and a
taxonomy TSV, which is the layout TaxonomyDbInfo expects.""",
    attrs = {
        "fasta": attr.label(
            allow_single_file = [".fasta", ".fa", ".fasta.gz", ".fa.gz"],
            mandatory = True,
            doc = "A SILVA `*_tax_silva.fasta(.gz)` export.",
        ),
        "version": attr.string(mandatory = True, doc = "SILVA release, e.g. '138.2'."),
        "_tool": attr.label(
            default = "//bio/private:silva_to_taxonomy_db",
            executable = True,
            cfg = "exec",
        ),
    },
)

_URL = "https://www.arb-silva.de/fileadmin/silva_databases/release_{dir}/Exports/SILVA_{version}_SSURef_NR99_tax_silva.fasta.gz"

_BUILD = """\
load("{silva}", "silva_taxonomy_db")

silva_taxonomy_db(
    name = "{version}",
    fasta = "{filename}",
    version = "{version}",
    visibility = ["//visibility:public"],
)
"""

def _silva_db_impl(rctx):
    version = rctx.attr.version
    urls = rctx.attr.urls or [_URL.format(dir = version.replace(".", "_"), version = version)]
    filename = "SILVA_%s.fasta.gz" % version
    rctx.download(url = urls, output = filename, sha256 = rctx.attr.sha256)
    rctx.file("BUILD.bazel", _BUILD.format(
        silva = str(Label("//bio/private:silva.bzl")),
        version = version,
        filename = filename,
    ))

silva_db = repository_rule(
    implementation = _silva_db_impl,
    doc = """Fetches a SILVA SSU release, pinned by sha256.

The repository has one target named after the version, e.g.
`@silva//:138.2`, that provides TaxonomyDbInfo.""",
    attrs = {
        "version": attr.string(mandatory = True, doc = "SILVA release, e.g. '138.2'."),
        "sha256": attr.string(mandatory = True, doc = "SHA-256 of the downloaded FASTA."),
        "urls": attr.string_list(doc = "Override the download URLs. Defaults to the SILVA NR99 export for `version`."),
    },
)
