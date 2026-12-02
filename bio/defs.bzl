load("//bio/private:fastq_qc.bzl", _fastq_qc = "fastq_qc")
load("//bio/private:providers.bzl", _FastqInfo = "FastqInfo")

fastq_qc = _fastq_qc
FastqInfo = _FastqInfo
