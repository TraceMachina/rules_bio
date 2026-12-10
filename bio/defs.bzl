load("//bio/private:fastq_qc.bzl", _fastq_qc = "fastq_qc")
load("//bio/private:golden_test.bzl", _golden_output_test = "golden_output_test")
load("//bio/private:providers.bzl", _ClassificationInfo = "ClassificationInfo", _FastqInfo = "FastqInfo")
load("//bio/private:trim_reads.bzl", _trim_reads = "trim_reads")

fastq_qc = _fastq_qc
golden_output_test = _golden_output_test
trim_reads = _trim_reads
ClassificationInfo = _ClassificationInfo
FastqInfo = _FastqInfo
