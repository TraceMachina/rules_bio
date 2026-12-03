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
    },
)
