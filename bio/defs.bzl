load("//bio/private:fastq_qc.bzl", _fastq_qc = "fastq_qc")
load("//bio/private:golden_test.bzl", _golden_output_test = "golden_output_test")
load("//bio/private:providers.bzl", _ClassificationInfo = "ClassificationInfo", _FastqInfo = "FastqInfo")

fastq_qc = _fastq_qc
golden_output_test = _golden_output_test
ClassificationInfo = _ClassificationInfo
FastqInfo = _FastqInfo
