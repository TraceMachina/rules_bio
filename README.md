
# rules_bio

Bazel rules for reproducible bioinformatics pipelines.

> ⚠️ Early development. APIs will change.

## Why

- **Reproducible:** every tool and reference is pinned by hash.
- **Incremental:** change one step and only that step re-runs.
- **Cached:** share results across a team with a remote cache like NativeLink.

## Rules

| Rule | What it does | Status |
|---|---|---|
| fastq_qc | Read count, bases, mean quality, GC% for a FASTQ | in review |
| FastqInfo | Provider carrying reads, sample and platform | in review |
| golden_output_test | Compares an output file to an expected file | in review |
| trim_reads | Adapter and quality trimming | planned |
| classify_16s | Taxonomic classification of 16S reads | planned |
| abundance_table | Per-sample taxon abundance table | planned |

## Usage

In MODULE.bazel:

    bazel_dep(name = "rules_bio", version = "0.0.1")

In a BUILD.bazel file:

    load("@rules_bio//bio:defs.bzl", "fastq_qc")

    fastq_qc(
        name = "sample1_qc",
        fastq = "sample1.fastq",
        platform = "illumina",
    )

## Development

    bazel test //tests/...

## License

Apache 2.0
