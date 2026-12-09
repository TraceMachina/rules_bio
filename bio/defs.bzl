load("//bio/private:fastq_qc.bzl", _fastq_qc = "fastq_qc")
load("//bio/private:fastq_reads.bzl", _fastq_reads = "fastq_reads")
load("//bio/private:golden_test.bzl", _golden_output_test = "golden_output_test")
load("//bio/private:providers.bzl", _FastqInfo = "FastqInfo")

fastq_qc = _fastq_qc
fastq_reads = _fastq_reads
golden_output_test = _golden_output_test
FastqInfo = _FastqInfo
