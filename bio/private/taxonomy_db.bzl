load(":providers.bzl", "TaxonomyDbInfo")

def _taxonomy_db_impl(ctx):
    if not ctx.attr.version or [c for c in ctx.attr.version.elems() if c in " \t\n"]:
        fail("%s: version must be non-empty and contain no whitespace, got %r" % (ctx.label, ctx.attr.version))
    index = ctx.file.index
    ranks = ctx.file.ranks
    files = [ctx.file.sequences, ctx.file.taxonomy] + ([index] if index else []) + ([ranks] if ranks else [])
    return [
        DefaultInfo(files = depset(files)),
        TaxonomyDbInfo(
            sequences = ctx.file.sequences,
            taxonomy = ctx.file.taxonomy,
            name = ctx.attr.db_name or ctx.label.name,
            version = ctx.attr.version,
            index = index,
            ranks = ranks,
        ),
    ]

taxonomy_db = rule(
    implementation = _taxonomy_db_impl,
    doc = "Wraps a 16S reference FASTA and its taxonomy table into a TaxonomyDbInfo.",
    attrs = {
        "sequences": attr.label(
            allow_single_file = [".fasta", ".fa", ".fna", ".fasta.gz", ".fa.gz", ".fna.gz"],
            mandatory = True,
            doc = "Reference 16S sequences in FASTA format.",
        ),
        "taxonomy": attr.label(
            allow_single_file = [".tsv", ".txt", ".tsv.gz", ".txt.gz"],
            mandatory = True,
            doc = "Tab-separated file: sequence ID, then a semicolon-separated lineage.",
        ),
        "db_name": attr.string(doc = "Database name, e.g. 'silva'. Defaults to the target name."),
        "version": attr.string(mandatory = True, doc = "Database release, e.g. '138.1'."),
        "ranks": attr.label(
            allow_single_file = [".tsv", ".txt"],
            doc = "Optional tab-separated file: a lineage prefix, then its rank, e.g. `Bacteria;Pseudomonadota<TAB>phylum`. Needed when lineages are not exactly domain to species in seven levels.",
        ),
        "index": attr.label(
            allow_single_file = [".mmi"],
            doc = "Optional prebuilt minimap2 index of `sequences`.",
        ),
    },
)
