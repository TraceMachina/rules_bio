load("//bio/private:fastq_qc.bzl", _fastq_qc = "fastq_qc")
load("//bio/private:fastq_reads.bzl", _fastq_reads = "fastq_reads")
load("//bio/private:golden_test.bzl", _golden_output_test = "golden_output_test")
load("//bio/private:providers.bzl", _ClassificationInfo = "ClassificationInfo", _FastqInfo = "FastqInfo", _TaxonomyDbInfo = "TaxonomyDbInfo")
load("//bio/private:taxonomy_db.bzl", _taxonomy_db = "taxonomy_db")
load("//bio/private:trim_reads.bzl", _trim_reads = "trim_reads")

fastq_qc = _fastq_qc
fastq_reads = _fastq_reads
golden_output_test = _golden_output_test
taxonomy_db = _taxonomy_db
trim_reads = _trim_reads
ClassificationInfo = _ClassificationInfo
FastqInfo = _FastqInfo
TaxonomyDbInfo = _TaxonomyDbInfo
