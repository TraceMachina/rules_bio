FastqInfo = provider(
    doc = "Sequencing reads for one sample, plus where they came from.",
    fields = {
        "reads": "File: the FASTQ file",
        "sample": "string: sample name",
        "platform": "string: 'illumina' or 'nanopore'",
    },
)
