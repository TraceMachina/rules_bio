load("//bio:defs.bzl", "TaxonomyDbInfo")

def _taxonomy_db_dump_impl(ctx):
    info = ctx.attr.db[TaxonomyDbInfo]
    out = ctx.actions.declare_file(ctx.label.name + ".txt")
    ctx.actions.write(out, "".join([
        "name\t%s\n" % info.name,
        "version\t%s\n" % info.version,
        "sequences\t%s\n" % info.sequences.short_path,
        "taxonomy\t%s\n" % info.taxonomy.short_path,
        "index\t%s\n" % (info.index.short_path if info.index else "None"),
    ]))
    return [DefaultInfo(files = depset([out]))]

taxonomy_db_dump = rule(
    implementation = _taxonomy_db_dump_impl,
    attrs = {"db": attr.label(providers = [TaxonomyDbInfo], mandatory = True)},
)

def _taxonomy_db_contents_impl(ctx):
    info = ctx.attr.db[TaxonomyDbInfo]
    out = ctx.actions.declare_file(ctx.label.name + ".txt")
    ctx.actions.run_shell(
        inputs = [info.sequences, info.taxonomy],
        outputs = [out],
        command = """
set -euo pipefail
{
  echo "== taxonomy"
  cat "$2"
  echo "== sequences"
  if [[ "$1" == *.gz ]]; then gzip -dc "$1"; else cat "$1"; fi
} > "$3"
""",
        arguments = [info.sequences.path, info.taxonomy.path, out.path],
        mnemonic = "TaxonomyDbContents",
        use_default_shell_env = True,
    )
    return [DefaultInfo(files = depset([out]))]

taxonomy_db_contents = rule(
    implementation = _taxonomy_db_contents_impl,
    doc = "Test-only: writes a TaxonomyDbInfo's taxonomy and decompressed sequences to one file.",
    attrs = {"db": attr.label(providers = [TaxonomyDbInfo], mandatory = True)},
)
