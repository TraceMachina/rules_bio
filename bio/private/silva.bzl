load(":providers.bzl", "TaxonomyDbInfo")

def _silva_taxonomy_db_impl(ctx):
    if not ctx.attr.version or [c for c in ctx.attr.version.elems() if c in " \t\n"]:
        fail("%s: version must be non-empty and contain no whitespace, got %r" % (ctx.label, ctx.attr.version))
    sequences = ctx.actions.declare_file(ctx.label.name + "/sequences.fasta.gz")
    taxonomy = ctx.actions.declare_file(ctx.label.name + "/taxonomy.tsv")
    inputs = [ctx.file.fasta]
    outputs = [sequences, taxonomy]
    arguments = [ctx.file.fasta.path, sequences.path, taxonomy.path]
    ranks = None
    if ctx.file.ranks:
        ranks = ctx.actions.declare_file(ctx.label.name + "/ranks.tsv")
        inputs.append(ctx.file.ranks)
        outputs.append(ranks)
        arguments += [ctx.file.ranks.path, ranks.path]
    ctx.actions.run(
        inputs = inputs,
        outputs = outputs,
        executable = ctx.executable._tool,
        arguments = arguments,
        mnemonic = "SilvaToTaxonomyDb",
        progress_message = "Splitting SILVA %s into sequences and taxonomy" % ctx.attr.version,
    )
    return [
        DefaultInfo(files = depset(outputs)),
        TaxonomyDbInfo(
            sequences = sequences,
            taxonomy = taxonomy,
            name = "silva",
            version = ctx.attr.version,
            index = None,
            ranks = ranks,
        ),
    ]

silva_taxonomy_db = rule(
    implementation = _silva_taxonomy_db_impl,
    doc = """Turns a SILVA FASTA export into a TaxonomyDbInfo.

SILVA puts each sequence's lineage in its FASTA header and stores RNA
bases. This rule splits the export into an ID-only, DNA FASTA and a
taxonomy TSV, which is the layout TaxonomyDbInfo expects. With `ranks`,
SILVA's rank table becomes the TaxonomyDbInfo ranks file.""",
    attrs = {
        "fasta": attr.label(
            allow_single_file = [".fasta", ".fa", ".fasta.gz", ".fa.gz"],
            mandatory = True,
            doc = "A SILVA `*_tax_silva.fasta(.gz)` export.",
        ),
        "ranks": attr.label(
            allow_single_file = [".txt", ".txt.gz"],
            doc = "SILVA's rank table for the same release, `tax_slv_ssu_<version>.txt(.gz)`. Without it, lineages deeper than seven levels cannot be classified.",
        ),
        "version": attr.string(mandatory = True, doc = "SILVA release, e.g. '138.2'."),
        "_tool": attr.label(
            default = "//bio/private:silva_to_taxonomy_db",
            executable = True,
            cfg = "exec",
        ),
    },
)

_RANKS_URL = "https://www.arb-silva.de/fileadmin/silva_databases/release_{dir}/Exports/taxonomy/tax_slv_ssu_{version}.txt.gz"
_URL = "https://www.arb-silva.de/fileadmin/silva_databases/release_{dir}/Exports/SILVA_{version}_SSURef_NR99_tax_silva.fasta.gz"

# Values are inserted with repr(), so they are always valid, escaped
# Starlark string literals.
_BUILD = """\
load({silva}, "silva_taxonomy_db")

silva_taxonomy_db(
    name = {version},
    fasta = {filename},
    ranks = {ranks_filename},
    version = {version},
    visibility = ["//visibility:public"],
)
"""

_HEX = "0123456789abcdef"
_VERSION_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-"

def _check(rctx):
    """Fails the fetch on inputs that would weaken the hash pin."""
    where = "silva_db(name = %r)" % getattr(rctx, "original_name", rctx.attr.name)
    hashes = []
    for attr in ["sha256", "taxonomy_sha256"]:
        value = getattr(rctx.attr, attr)
        sha256 = value.lower()
        if not sha256:
            fail("%s: %s must not be empty. An empty hash would skip verification." % (where, attr))
        if len(sha256) != 64 or [c for c in sha256.elems() if c not in _HEX.elems()]:
            fail("%s: %s must be 64 hex characters, got %r" % (where, attr, value))
        hashes.append(sha256)
    if [u for u in rctx.attr.urls + rctx.attr.taxonomy_urls if not u]:
        fail("%s: urls and taxonomy_urls must not contain empty entries" % where)
    version = rctx.attr.version
    if not version or [c for c in version.elems() if c not in _VERSION_CHARS.elems()]:
        fail("%s: version must be non-empty and use only letters, digits, '.', '_' or '-', got %r" % (where, version))
    return hashes

def _silva_db_impl(rctx):
    sha256, taxonomy_sha256 = _check(rctx)
    version = rctx.attr.version
    urls = rctx.attr.urls or [_URL.format(dir = version.replace(".", "_"), version = version)]
    filename = "SILVA_%s.fasta.gz" % version
    rctx.download(url = urls, output = filename, sha256 = sha256)

    # SILVA's rank of every lineage path, e.g. which level is the phylum.
    # Lineages are not all seven levels deep, so ranks cannot be counted.
    ranks_urls = rctx.attr.taxonomy_urls or [_RANKS_URL.format(dir = version.replace(".", "_"), version = version)]
    ranks_filename = "tax_slv_ssu_%s.txt.gz" % version
    rctx.download(url = ranks_urls, output = ranks_filename, sha256 = taxonomy_sha256)
    rctx.file("BUILD.bazel", _BUILD.format(
        silva = repr(str(Label("//bio:defs.bzl"))),
        version = repr(version),
        filename = repr(filename),
        ranks_filename = repr(ranks_filename),
    ))

silva_db = repository_rule(
    implementation = _silva_db_impl,
    doc = """Fetches a SILVA SSU release, pinned by sha256.

The repository has one target named after the version, e.g.
`@silva//:138.2`, that provides TaxonomyDbInfo.""",
    attrs = {
        "version": attr.string(mandatory = True, doc = "SILVA release, e.g. '138.2'."),
        "sha256": attr.string(mandatory = True, doc = "SHA-256 of the downloaded FASTA, 64 hex characters. Required and never empty."),
        "taxonomy_sha256": attr.string(mandatory = True, doc = "SHA-256 of the release's rank table, `tax_slv_ssu_<version>.txt.gz`, 64 hex characters. Required and never empty."),
        "taxonomy_urls": attr.string_list(doc = "Override the rank table's download URLs. Defaults to the SILVA taxonomy export for `version`."),
        "urls": attr.string_list(doc = "Override the download URLs. Defaults to the SILVA NR99 export for `version`."),
    },
)
