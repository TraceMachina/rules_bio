FastqInfo = provider(
    doc = "Sequencing reads for one sample, plus where they came from.",
    fields = {
        "reads": "File: the FASTQ file",
        "sample": "string: sample name",
        "platform": "string: 'illumina' or 'nanopore'",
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
- `rank`: deepest rank assigned, one of `domain`, `phylum`, `class`,
  `order`, `family`, `genus`, `species`, or `unclassified`.
- `confidence`: a number from 0 to 1. Its meaning depends on the
  classifier, e.g. alignment identity for minimap2. `0` for unclassified
  reads.
""",
    fields = {
        "assignments": "File: TSV of read_id, taxon, rank, confidence",
        "sample": "string: sample name, carried forward from FastqInfo",
        "database": "string: name and version of the reference used, e.g. 'silva 138.1'",
    },
)
