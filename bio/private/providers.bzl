FastqInfo = provider(
    doc = "Sequencing reads for one sample, plus where they came from.",
    fields = {
        "reads": "File: the FASTQ file",
        "sample": "string: sample name",
        "platform": "string: 'illumina' or 'nanopore'",
    },
)

TaxonomyDbInfo = provider(
    doc = "A pinned 16S reference database used to assign taxa to reads.",
    fields = {
        "sequences": "File: reference 16S sequences in FASTA format",
        "taxonomy": "File: TSV mapping each sequence ID to a taxonomic lineage",
        "name": "string: database name, e.g. 'silva'",
        "version": "string: database release, e.g. '138.1'",
        "index": "File or None: optional prebuilt minimap2 index (.mmi)",
        "ranks": "File or None: TSV mapping each lineage prefix to its rank, e.g. 'Bacteria;Pseudomonadota<TAB>phylum'. None means lineages have at most seven levels, read by position",
    },
)

ClassificationInfo = provider(
    doc = """Per-read taxonomic assignments for one sample.

The `assignments` file is a tab-separated table with a header row and one
row per input read, unclassified reads included:

    read_id	taxon	rank	confidence

- `read_id`: the FASTQ read name, without the leading `@` and anything
  after the first whitespace.
- `taxon`: semicolon-separated lineage, truncated at `rank`, in the same
  form as the `TaxonomyDbInfo` taxonomy file. `unclassified` when the
  read was not assigned.
- `rank`: rank of `taxon`, or `unclassified`. Looked up in the
  database's ranks file when it has one, so it can be any rank the
  database uses, e.g. `subclass`. Otherwise one of `domain`, `phylum`,
  `class`, `order`, `family`, `genus`, `species`, by position.
- `confidence`: a number from 0 to 1. Its meaning depends on the
  classifier, e.g. alignment identity for minimap2. `0` for unclassified
  reads.

`database` identifies the reference as `"<name> <version>"`, taken from
the `TaxonomyDbInfo` used: its `name` and `version` fields joined by a
single space, with no other formatting, e.g. `"silva 138.2"`. Rules that
emit ClassificationInfo must build it this way, so `abundance_table` can
compare samples with a plain string equality check.
""",
    fields = {
        "assignments": "File: TSV of read_id, taxon, rank, confidence",
        "sample": "string: sample name, carried forward from FastqInfo",
        "database": "string: '<name> <version>' of the TaxonomyDbInfo used, joined by one space, e.g. 'silva 138.2'",
        "ranks": "File or None: the ranks file of the TaxonomyDbInfo used, so later steps can find a rank's level in a taxon",
    },
)
