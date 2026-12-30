"""Repository rule for fetching pinned SRA reads. Use with `use_repo_rule`."""

load("//bio/private:sra.bzl", _sra_fastq = "sra_fastq")

sra_fastq = _sra_fastq
