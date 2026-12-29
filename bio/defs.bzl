load("//bio/private:abundance_table.bzl", _abundance_table = "abundance_table")
load("//bio/private:classify_16s.bzl", _classify_16s = "classify_16s")
load("//bio/private:fastq_qc.bzl", _fastq_qc = "fastq_qc")
load("//bio/private:golden_test.bzl", _golden_output_test = "golden_output_test")
load("//bio/private:pipeline.bzl", _microbiome_16s_pipeline = "microbiome_16s_pipeline")
load("//bio/private:providers.bzl", _ClassificationInfo = "ClassificationInfo", _FastqInfo = "FastqInfo", _TaxonomyDbInfo = "TaxonomyDbInfo")
load("//bio/private:taxonomy_db.bzl", _taxonomy_db = "taxonomy_db")
load("//bio/private:trim_reads.bzl", _trim_reads = "trim_reads")

abundance_table = _abundance_table
classify_16s = _classify_16s
fastq_qc = _fastq_qc
golden_output_test = _golden_output_test
microbiome_16s_pipeline = _microbiome_16s_pipeline
taxonomy_db = _taxonomy_db
trim_reads = _trim_reads
ClassificationInfo = _ClassificationInfo
FastqInfo = _FastqInfo
TaxonomyDbInfo = _TaxonomyDbInfo
