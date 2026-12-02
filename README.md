# rules_bio
Bazel rules for running Bioinformatics Pipelines

# rules_bio
Bazel rules for reproducible bioinformatics pipelines.
> ⚠️ Early development: APIs will change.
## Why
Bioinformatics pipelines are chains of tools turning reads into results.
`rules_bio` models each step as a hermetic Bazel action, so you get:
- **Reproducibility**: pinned tools and inputs, so the same data gives the same results
- **Incremental runs**: only steps affected by a change rerun
- **Caching and remote execution**: share results across a team (e.g. with NativeLink)
## Rules
| Rule | Status | What it does |
|---|---|---|
| `fastq_qc` | 🚧 in review | Read count, bases, mean quality, GC% |
| `golden_output_test` | 🚧 in review | Compare an output to a known-good file |
| `FastqInfo` (provider) | 🚧 in review | Reads + sample name + platform |
| `trim_reads` | 📋 planned | Remove primers and low-quality ends |
| `classify_16s` | 📋 planned | Assign 16S reads to taxa |
| `abundance_table` | 📋 planned | Samples × taxa counts |

## Usage
```starlark
# MODULE.bazel
bazel_dep(name = "rules_bio", version = "0.0.1")

# BUILD.bazel
load("@rules_bio//bio:defs.bzl", "fastq_qc")

fastq_qc(
    name = "sample1_qc",
    fastq = "sample1.fastq",
    platform = "nanopore",
)

## Development

```
bazel test //tests/...
```

## License

Apache 2.0


