# rules_bio

Bazel rules for reproducible bioinformatics pipelines.

> ⚠️ Early development. APIs will change.

## Why Bazel for bioinformatics?

A typical sequencing analysis is a chain of command-line tools: raw reads
come off the instrument as FASTQ, get quality-checked and trimmed, then
flow into classification, alignment, or assembly, and finally into
per-sample summary tables. Each step reads the previous step's files and
writes new ones.

Most pipelines wire these steps together with shell scripts or a workflow
manager and rely on convention to keep inputs, tool versions, and outputs
in sync. That breaks down in familiar ways: a reference database gets
silently updated, one sample is re-run with a different trimmer version,
or a tweak to a late step forces every sample to be re-processed from
scratch.

Bazel treats the pipeline as a build graph instead. Every step is an
action with declared inputs and outputs, and the whole graph is hashed.

- **Reproducible:** every tool and reference is pinned by hash. Re-running
  a year later gives byte-identical results.
- **Incremental:** change one step and only that step, and the steps
  downstream of it, re-run. Fix a bug in the abundance table and the
  classification results are reused as-is.
- **Cached:** share results across a team with a remote cache like
  NativeLink. If a colleague has already run QC on `sample1.fastq`, your
  build fetches the report instead of recomputing it.
- **Hermetic:** actions see only their declared inputs, so an output cannot
  depend on a file that is not in the graph.

## What the pipeline does

The first pipeline in `rules_bio` identifies which bacteria are present in
a sample, and in what proportions, from DNA sequencing reads. This is the
core question in microbiome studies: what lives in this gut, soil, water
or clinical swab, and how does that community differ between conditions?

### The 16S approach

Sequencing every genome in a mixed bacterial community is expensive and
hard to interpret. Instead, most studies sequence a single marker gene
that every bacterium carries: the **16S ribosomal RNA gene**. It is about
1,500 base pairs long and has two useful properties.

- **Conserved regions** are nearly identical across all bacteria. PCR
  primers designed against them amplify the gene from every species in
  the sample at once, without knowing in advance what is there.
- **Hypervariable regions** between them (named V1 through V9) differ
  between species. Reading those regions and matching them against a
  reference database of known 16S sequences tells you which bacterium
  each read came from.

A typical run amplifies one or two hypervariable regions, for example
V3-V4 on Illumina or the full gene on Nanopore, and sequences the
resulting fragments. The output is a FASTQ file per sample containing
tens of thousands to millions of reads, each a noisy snapshot of one
bacterium's 16S gene.

### From reads to a species table

The pipeline turns those FASTQ files into a table of species counts per
sample in four steps.

| Step | Rule | What happens | Why it matters |
|---|---|---|---|
| 1. Quality control | `fastq_qc` | Count reads and bases, compute mean quality and GC content | Catches failed runs and contaminated samples before any compute is spent on them |
| 2. Trimming | `trim_reads` | Remove PCR primer sequences and low-quality bases from read ends | Primer bases are synthetic and would mismatch every reference. Low-quality tails cause false species calls |
| 3. Classification | `classify_16s` | Align each read to a 16S reference database such as SILVA using minimap2 and assign it a taxon | This is the identification step. A read that matches a reference at high identity is called as that species or genus |
| 4. Aggregation | `abundance_table` | Count reads per taxon for every sample and assemble a samples-by-species matrix | Downstream statistics, plots and comparisons all start from this table |

The result is the standard input for ecological analysis: alpha
diversity within a sample, beta diversity between samples, and
differential abundance between groups.

### Where Bazel helps specifically

- The reference database is the single largest source of
  irreproducibility in 16S studies. Pinning it by hash as a
  `TaxonomyDbInfo` dependency means two labs running the same BUILD file
  get the same species calls.
- Classification is the expensive step. With a remote cache, adding a
  new sample to a study re-runs classification only for that sample.
- `FastqInfo` carries the sequencing platform, so trimming and
  classification can pick parameters suited to short accurate Illumina
  reads or long error-prone Nanopore reads without the user repeating
  that choice at every step.

## Architecture

The repository is organised in four layers. Lower layers know nothing
about the ones above them.

```mermaid
flowchart TB
    subgraph L1["1. Foundations"]
        direction LR
        tc["Toolchains<br/>pinned minimap2, seqkit, python"]
        data["Data fetching<br/>SRA reads + 16S database, pinned by hash"]
        test["Test helpers<br/>golden_output_test, tiny mock data"]
    end

    subgraph L2["2. Providers (envelopes between rules)"]
        direction LR
        fi["FastqInfo<br/>reads, sample name, platform"]
        ci["ClassificationInfo<br/>per-read taxa"]
        ti["TaxonomyDbInfo<br/>reference database"]
    end

    subgraph L3["3. Analysis rules"]
        qc["fastq_qc ✅ done"] --> trim["trim_reads<br/>remove primers + low quality"]
        trim --> cls["classify_16s<br/>reads → species per read"]
        cls --> abund["abundance_table<br/>samples × species counts"]
    end

    subgraph L4["4. Pipelines (user-facing macros)"]
        pipe["microbiome_16s_pipeline(name, samples, db)"]
    end

    L1 --> L2
    L2 --> L3
    L3 --> L4
```

| Layer | Contents | Purpose |
|---|---|---|
| **Foundations** | Toolchains for minimap2, seqkit and Python; repository rules that fetch SRA reads and a 16S reference database pinned by hash; `golden_output_test` and tiny mock FASTQ data | Everything a rule needs to run hermetically and be tested |
| **Providers** | `FastqInfo`, `ClassificationInfo`, `TaxonomyDbInfo` | Typed envelopes that carry files plus metadata between rules, so a rule declares what it accepts rather than guessing from filenames |
| **Analysis rules** | `fastq_qc`, `trim_reads`, `classify_16s`, `abundance_table` | One rule per pipeline step. Each consumes providers from the layer below and emits new ones |
| **Pipelines** | `microbiome_16s_pipeline` | Macros that wire the analysis rules together for a common study design, so most users never write a rule-by-rule BUILD file |

## Rules

| Rule | What it does | Status |
|---|---|---|
| `fastq_qc` | Read count, bases, mean quality, GC% for a FASTQ | merged ([#1](https://github.com/modernmedici/rules_bio/pull/1)) |
| `FastqInfo` | Provider carrying reads, sample and platform | merged ([#2](https://github.com/modernmedici/rules_bio/pull/2)) |
| `golden_output_test` | Compares an output file to an expected file | merged ([#6](https://github.com/modernmedici/rules_bio/pull/6)) |
| `ClassificationInfo` | Provider carrying per-read taxonomic assignments | in review |
| `TaxonomyDbInfo` | Provider carrying a pinned 16S reference database | in review |
| `taxonomy_db` | Wraps a reference FASTA and taxonomy table into `TaxonomyDbInfo` | in review |
| `silva_db` | Repository rule that fetches a SILVA release, pinned by hash, as `TaxonomyDbInfo` | in review |
| `silva_taxonomy_db` | Turns a SILVA FASTA export into `TaxonomyDbInfo` | in review |
| `trim_reads` | Primer, quality and length trimming | in review |
| `classify_16s` | Assigns a taxon to every read by aligning it to a 16S database | in review |
| `abundance_table` | Combines samples into a taxa-by-samples count or proportion table | in review |
| `microbiome_16s_pipeline` | Macro wiring QC, trimming, classification and abundance for many samples | planned |

### `fastq_qc`

Runs basic quality control over one FASTQ file and writes a tab-separated
report with four metrics:

| Metric | Meaning |
|---|---|
| `reads` | Number of sequencing reads in the file |
| `bases` | Total number of bases across all reads |
| `mean_quality` | Mean Phred quality score (Phred+33 encoding) |
| `gc_percent` | Percentage of bases that are G or C |

These are the first numbers you look at after a run. Read and base counts
confirm the sequencing depth you paid for. Mean quality below roughly 30
suggests the run or a subset of cycles had problems. GC content far from
the expected value for your organism hints at contamination or
adapter read-through.

```python
load("@rules_bio//bio:defs.bzl", "fastq_qc")

fastq_qc(
    name = "sample1_qc",
    fastq = "sample1.fastq",
    sample = "sample1",       # defaults to the target name
    platform = "illumina",    # or "nanopore"
)
```

The output file is `sample1_qc_qc.txt`. The target also returns a
`FastqInfo` provider so downstream rules can consume the reads without
re-declaring them.

### `FastqInfo`

A Starlark provider describing one sample's reads. It is the glue that
lets rules in this repository be chained.

| Field | Type | Meaning |
|---|---|---|
| `reads` | `File` | The FASTQ file |
| `sample` | `string` | Sample name |
| `platform` | `string` | `"illumina"` or `"nanopore"` |

Any rule that emits `FastqInfo` can feed any rule that accepts it. Rules
can also branch on `platform`, for example to choose different trimming
parameters for long noisy nanopore reads than for short accurate Illumina
reads.

To write your own rule that consumes it:

```python
load("@rules_bio//bio:defs.bzl", "FastqInfo")

def _my_rule_impl(ctx):
    info = ctx.attr.src[FastqInfo]
    # info.reads is the FASTQ File, info.sample and info.platform are strings
    ...

my_rule = rule(
    implementation = _my_rule_impl,
    attrs = {"src": attr.label(providers = [FastqInfo])},
)
```

### `ClassificationInfo`

A provider carrying the taxonomic assignment of every read in one sample.
`classify_16s` will emit it and `abundance_table` will consume it.

| Field | Type | Meaning |
|---|---|---|
| `assignments` | `File` | TSV of per-read assignments, format below |
| `sample` | `string` | Sample name, carried forward from `FastqInfo` |
| `database` | `string` | The reference used, as `"<name> <version>"`, e.g. `"silva 138.2"` |
| `ranks` | `File` or `None` | The ranks file of the `TaxonomyDbInfo` used, passed through so `abundance_table` can find a rank's level in a taxon |

Recording the database lets `abundance_table` refuse to merge samples
that were classified against different references.

`database` is always the `name` and `version` fields of the
`TaxonomyDbInfo` used, joined by a single space, with no other
formatting. A database declared with `name = "silva"` and
`version = "138.2"` becomes `"silva 138.2"`. Any rule that emits
`ClassificationInfo` must build the string this way, so that comparing
two samples is a plain string equality check.

The assignments file has a header row, then one row per input read.
Unclassified reads are included so totals match the input read count.

```
read_id	taxon	rank	confidence
read1	Bacteria;Pseudomonadota;Gammaproteobacteria;Enterobacterales;Enterobacteriaceae;Escherichia;Escherichia coli	species	0.99
read2	Bacteria;Bacillota;Bacilli;Bacillales;Bacillaceae;Bacillus	genus	0.94
read3	unclassified	unclassified	0
```

| Column | Meaning |
|---|---|
| `read_id` | FASTQ read name, without the leading `@` and anything after the first whitespace |
| `taxon` | Semicolon-separated lineage, truncated at `rank`, or `unclassified` |
| `rank` | Rank of the taxon, or `unclassified`. One of `domain`, `phylum`, `class`, `order`, `family`, `genus`, `species` for a database without a ranks file. With one, any rank the database uses, e.g. `subclass` or `major_clade` |
| `confidence` | 0 to 1. Meaning depends on the classifier, e.g. alignment identity for minimap2. `0` for unclassified reads |

### `TaxonomyDbInfo` and `taxonomy_db`

`TaxonomyDbInfo` describes a 16S reference database. `classify_16s` will
accept any target that provides it, so swapping databases is a one-line
change.

| Field | Type | Meaning |
|---|---|---|
| `sequences` | `File` | Reference 16S sequences in FASTA format |
| `taxonomy` | `File` | TSV mapping each sequence ID to a semicolon-separated lineage |
| `name` | `string` | Database name, e.g. `"silva"` |
| `version` | `string` | Release, e.g. `"138.1"` |
| `index` | `File` or `None` | Optional prebuilt minimap2 index (`.mmi`) |
| `ranks` | `File` or `None` | Optional TSV giving the rank of each lineage prefix. See [Ranks](#ranks) |

`taxonomy_db` builds one from files you already have:

```python
load("@rules_bio//bio:defs.bzl", "taxonomy_db")

taxonomy_db(
    name = "silva",
    sequences = "silva_138.1_16S.fasta",
    taxonomy = "silva_138.1_taxonomy.tsv",
    version = "138.1",          # required, so results record which release was used
)
```

The taxonomy file has one line per reference sequence:

```
ecoli_1	Bacteria;Pseudomonadota;Gammaproteobacteria;Enterobacterales;Enterobacteriaceae;Escherichia;Escherichia coli
```

#### Ranks

A lineage is a list of names. Which name is the phylum or the genus is
not always a matter of counting. In SILVA 138.2 every bacterial and
archaeal lineage has seven levels, domain to species, but eukaryotic
lineages have from 3 to 20:

```
Eukaryota;Haptophyta;Prymnesiophyceae;Phaeocystis;Phaeocystis globosa
Eukaryota;Amorphea;Obazoa;Opisthokonta;Holozoa;Choanozoa;Metazoa;Animalia;...;Mammalia;Rattus norvegicus
```

Counting would call the first one a family and file the second under
`Metazoa` as its species. So a database can carry a ranks file, one line
per lineage prefix:

```
Eukaryota	domain
Eukaryota;Haptophyta	kingdom
Eukaryota;Haptophyta;Prymnesiophyceae	phylum
Eukaryota;Haptophyta;Prymnesiophyceae;Phaeocystis	genus
```

```python
taxonomy_db(
    name = "my_db",
    sequences = "my_db.fasta",
    taxonomy = "my_db_taxonomy.tsv",
    ranks = "my_db_ranks.tsv",
    version = "1",
)
```

- Every level above the last one in a lineage must be in the file. The
  last level is the reference's organism name. If it is not in the file
  it is reported as `species`.
- Rank names are the database's own. `abundance_table` collapses to the
  seven standard ones and passes over the rest.
- **Without a ranks file**, lineages are read by position, domain to
  species, and may have fewer than seven levels. A lineage deeper than
  seven fails the build with its file and line, because its ranks cannot
  be known. It is never mislabelled.

`silva_db` supplies the ranks file for SILVA.

### `silva_db`: pinned SILVA releases

[SILVA](https://www.arb-silva.de/) is the most widely used 16S reference
database. `silva_db` is a repository rule that downloads one release of
the SSU NR99 export and checks it against a pinned SHA-256, so the
reference cannot change underneath you. The repository has one target,
named after the version, that provides `TaxonomyDbInfo`.

In MODULE.bazel:

```python
silva_db = use_repo_rule("@rules_bio//bio:silva.bzl", "silva_db")

silva_db(
    name = "silva",
    version = "138.2",
    sha256 = "c779f51f1c605377f23d240005cbdd96068a77fdf85117f15d9f598b138a2072",
    taxonomy_sha256 = "847c794b0a3a5f4e66ca09682f349d28e96e44e5069a29bb4f358ae804169d42",
)
```

It downloads two files: the sequences, about 200 MB, and SILVA's rank
table for the release, about 200 KB. Each has its own hash.

Then pass `@silva//:138.2` anywhere a `TaxonomyDbInfo` is expected.

SILVA's FASTA puts each sequence's lineage in its header and stores RNA
bases (`U`). A build action, `silva_taxonomy_db`, splits the download
into an ID-only, DNA FASTA (`sequences.fasta.gz`) and a `taxonomy.tsv`,
the layout `TaxonomyDbInfo` expects. It also turns SILVA's rank table
into the `ranks` file, and fails if any lineage has a level the table
does not cover. It is an ordinary cached action, so it runs once per
release.

#### Pinning a different release

1. Pick a release from the
   [SILVA archive](https://www.arb-silva.de/download/archive/). The
   default URL is
   `https://www.arb-silva.de/fileadmin/silva_databases/release_<X_Y>/Exports/SILVA_<X.Y>_SSURef_NR99_tax_silva.fasta.gz`.
2. Download it once and compare it with the `.md5` file published next to
   it.
3. Record the hash from `shasum -a 256` as `sha256` and set `version`.
4. Do the same for the rank table,
   `.../release_<X_Y>/Exports/taxonomy/tax_slv_ssu_<X.Y>.txt.gz`, and
   record its hash as `taxonomy_sha256`.

If a release uses a different file name, or you want the full SSURef
export instead of NR99, pass `urls` explicitly, and `taxonomy_urls` for
the rank table. A wrong or stale hash
fails the fetch, so a silently re-published file is caught.

`silva_taxonomy_db` can also be used directly on a SILVA export you
already have:

```python
load("@rules_bio//bio:defs.bzl", "silva_taxonomy_db")

silva_taxonomy_db(
    name = "silva",
    fasta = "SILVA_138.2_SSURef_NR99_tax_silva.fasta.gz",
    ranks = "tax_slv_ssu_138.2.txt.gz",   # optional, but eukaryotes need it
    version = "138.2",
)
```

### `trim_reads`

Removes PCR primers and low-quality bases from one sample's reads.
Primer bases are synthetic and mismatch every reference, and
low-quality tails cause false species calls, so this runs before
classification.

```python
load("@rules_bio//bio:defs.bzl", "trim_reads")

trim_reads(
    name = "sample1_trimmed",
    src = ":sample1_qc",                       # anything providing FastqInfo
    forward_primer = "CCTACGGGNGGCWGCAG",      # 341F (V3-V4)
    reverse_primer = "GACTACHVGGGTATCTAATCC",  # 805R, as ordered
)
```

Each read goes through three steps:

1. **Primers.** The forward primer is searched near the 5' end, and the
   reverse complement of the reverse primer near the 3' end. Matching
   uses edit distance, so mismatches, insertions and deletions all
   count, and IUPAC degenerate bases (`N`, `W`, `H`, ...) are honoured.
   If the read is on the other strand it is reverse-complemented, so all
   output reads share one orientation. The primers and anything outside
   them, such as adapters and barcodes, are removed.
2. **Quality.** Low-quality bases are trimmed from both ends with the
   running-sum algorithm used by BWA and cutadapt.
3. **Length.** Reads outside `min_length` to `max_length` are dropped.

The output `<name>.fastq` provides a new `FastqInfo` with the same
`sample` and `platform`, so it chains into `fastq_qc` or `classify_16s`.
A report of read counts is in the `report` output group. This one is
from the Nanopore 16S run SRR37290071, trimmed with 27F/1492R and
`require_both_primers = False`:

```
$ bazel build //:sample1_trimmed --output_groups=report
$ cat bazel-bin/sample1_trimmed_trim_report.txt
reads_in              649
no_primer             60
reverse_complemented  151
too_short             140
too_long              26
reads_out             423
```

Integer attributes default to values suited to the input's platform.
Set any of them to override:

| Attribute | illumina | nanopore | Meaning |
|---|---|---|---|
| `max_primer_errors` | 2 | 4 | Edits allowed per primer match |
| `primer_search_window` | 10 | 150 | Extra bases searched beyond the primer length, for spacers, adapters and barcodes |
| `min_quality` | 20 | 10 | Phred cutoff for end trimming. 0 disables |
| `min_length` | 100 | 1000 | Shorter reads are dropped |
| `max_length` | 0 (none) | 2000 | Longer reads are dropped |

By default a read must contain every primer you supply. Set
`require_both_primers = False` to keep reads where only one is found.
That suits Nanopore runs with many partial reads, and Illumina reads
shorter than the amplicon. Leaving out both primers skips primer
trimming entirely.

### `classify_16s`

Assigns a taxon to every read by aligning it against a 16S reference
database. This is the identification step of the pipeline.

```python
load("@rules_bio//bio:defs.bzl", "classify_16s")

classify_16s(
    name = "sample1_taxa",
    src = ":sample1_trimmed",     # anything providing FastqInfo
    database = "@silva//:138.2",  # anything providing TaxonomyDbInfo
)
```

How a read is classified:

1. **Align.** minimap2 from the toolchain aligns every read to the
   database with base-level alignment (`-c`), keeping secondary hits
   (`-N 50`). The preset follows `FastqInfo.platform`: `-x sr` for
   Illumina, `-x map-ont` for Nanopore.
2. **Filter.** Hits must reach `min_identity` (matching bases over the
   alignment length) and `min_coverage` (fraction of the read aligned).
   The coverage check stops a chimeric read from being called on the
   strength of a short perfect match.
3. **Resolve ties.** 16S genes are often identical across closely
   related species. When several references share the best alignment
   score, the read gets the **lowest common ancestor** of their lineages,
   e.g. the genus instead of an arbitrary species.

Reads with no qualifying hit are reported as `unclassified`. The output
`<name>_assignments.tsv` is in the `ClassificationInfo` format, with
`confidence` set to the best hit's identity, and `database` recorded as
`"<name> <version>"`. The raw PAF alignments are in the `alignments`
output group.

| Attribute | Default | Meaning |
|---|---|---|
| `min_identity` | `"0.97"` Illumina, `"0.90"` Nanopore | Minimum alignment identity, 0 to 1 |
| `min_coverage` | `"0.8"` | Minimum fraction of the read that must align, 0 to 1 |

Both are strings because Bazel has no float attribute type. They are
checked at analysis time.

The rank of each call comes from the database's [ranks file](#ranks)
when it has one, as `@silva` targets do. A read tied between two orders
of one subclass is reported as `subclass`, whatever its depth. Without a
ranks file, rank follows position in the lineage, and a lineage deeper
than seven levels fails the build.

Alignment and assignment are separate actions. Changing only the taxonomy
file re-runs just the assignment step. Changing the reference sequences
re-runs alignment too. QC and trimming are untouched either way.

If the `TaxonomyDbInfo` has a prebuilt `index` (`.mmi`), minimap2 uses
it. Otherwise it indexes `sequences` in memory on each run. For SILVA
138.2 NR99 (510,495 sequences), indexing plus aligning 423 Nanopore reads
took about 14 seconds and 4.6 GB of memory on an Apple M-series laptop.

With SILVA, many references end in placeholder organism names such as
`uncultured bacterium`, and reads matching them are reported at
`species` rank. Treat those as genus-level calls.

### `abundance_table`

Combines per-sample classifications into one table: a row per taxon, a
column per sample. This is the standard input for diversity and
differential-abundance analysis.

```python
load("@rules_bio//bio:defs.bzl", "abundance_table")

abundance_table(
    name = "study_genus",
    srcs = [":gut_taxa", ":skin_taxa"],   # anything providing ClassificationInfo
    rank = "genus",                       # domain, phylum, ..., species (default)
    relative = False,                     # True for per-sample proportions
)
```

The output `<name>.tsv` has a `taxon` column, then one column per sample
in `srcs` order. Every read lands in exactly one row, so each column sums
to the sample's read count, or to 1 with `relative = True`:

```
taxon                                                       gut  skin
Bacteria;Pseudomonadota;...;Enterobacteriaceae;Escherichia  4    1
Bacteria;Bacillota;Bacilli;Bacillales;Bacillaceae;Bacillus  3    0
Bacteria;Bacillota;...;Staphylococcaceae;Staphylococcus     0    3
Bacteria;Bacillota;...;Staphylococcaceae;unresolved         0    1
unclassified                                                1    3
```

| Row | Reads counted |
|---|---|
| A lineage cut to `rank` | Reads classified at `rank` or deeper |
| `<lineage>;unresolved` | Reads classified only above `rank`, e.g. a read tied between species of one genus, in a species table. They are placed, just not to the rank asked for, so they are kept rather than dropped |
| `unclassified` | Reads with no qualifying hit |

Rows are sorted by total count across samples, then by name, with
`unclassified` last.

When the inputs come from a database with a [ranks file](#ranks), a
lineage is cut at the level that has the requested rank, wherever it
sits. A phylum table puts a rat read under `...;Chordata;Vertebrata`,
its phylum in SILVA and the thirteenth level of its lineage. Some
lineages have no level of the requested rank, e.g. a genus filed straight
under a class in a family table. Those are cut just above their first
deeper level and also end in `;unresolved`. Without a ranks file,
lineages are cut by position.

`abundance_table` fails at analysis time, before anything runs, if:

- `srcs` were classified against different databases. The same read can
  get different taxa from different references, so the counts wouldn't
  be comparable. The error lists which inputs used which database.
- Two inputs share a sample name, because sample names become the column
  headers.

Sample names come from `FastqInfo.sample`, which `fastq_qc` defaults to
its own target name. Set `sample` on the first rule in each chain, e.g.
`fastq_qc(name = "gut_qc", sample = "gut", ...)`, or the columns will be
headed `gut_qc`.

Adding a sample to `srcs` re-runs only that sample's trimming and
classification, plus this aggregation. The other samples' results are
reused from the cache.

### `golden_output_test`

A test rule that diffs a target's single output file against a checked-in
expected file. Bioinformatics tools are usually deterministic given fixed
inputs, so a golden file is a cheap and strict regression test. If the
output drifts, the test fails and prints a unified diff.

```python
load("@rules_bio//bio:defs.bzl", "golden_output_test")

golden_output_test(
    name = "sample1_qc_test",
    actual = ":sample1_qc",
    expected = "sample1_expected_qc.txt",
)
```

The `actual` target must produce exactly one file.

## Chaining rules into a pipeline

Rules pass data to each other through providers. `DefaultInfo` carries
the output files, which is how a test or a downstream `genrule` sees
them. The typed providers carry files plus metadata, which is how the
sequencing-aware rules see them:

| Provider | Emitted by | Consumed by |
|---|---|---|
| `FastqInfo` | `fastq_qc`, `trim_reads` | `trim_reads`, `classify_16s` |
| `TaxonomyDbInfo` | database fetch rules | `classify_16s` |
| `ClassificationInfo` | `classify_16s` | `abundance_table` |

Here is the intended shape of a 16S amplicon pipeline once the planned
rules land. Each arrow is a provider dependency, and Bazel re-runs only
the steps whose inputs changed.

```
sample1.fastq
    │
    ├──▶ fastq_qc ──────────────▶ sample1_qc.txt ──▶ golden_output_test
    │
    └──▶ trim_reads ──(FastqInfo)──▶ classify_16s ──(ClassificationInfo)──▶ abundance_table
                                        ▲                                        ▲
                       @silva (TaxonomyDbInfo)                                   │
                                                                                 │
sample2.fastq ──▶ trim_reads ──(FastqInfo)──▶ classify_16s ──(ClassificationInfo)┘
```

In BUILD form:

```python
load("@rules_bio//bio:defs.bzl",
     "fastq_qc", "trim_reads", "classify_16s", "abundance_table")

fastq_qc(
    name = "sample1_qc",
    fastq = "sample1.fastq",
    platform = "illumina",
)

trim_reads(
    name = "sample1_trimmed",
    src = ":sample1_qc",        # consumes FastqInfo, inherits sample + platform
    forward_primer = "CCTACGGGNGGCWGCAG",
    reverse_primer = "GACTACHVGGGTATCTAATCC",
)

classify_16s(
    name = "sample1_taxa",
    src = ":sample1_trimmed",     # FastqInfo
    database = "@silva//:138.2",  # TaxonomyDbInfo, pinned by hash in MODULE.bazel
)

abundance_table(
    name = "all_samples",
    srcs = [":sample1_taxa", ":sample2_taxa"],   # ClassificationInfo
    rank = "genus",
)
```

Because `trim_reads` takes a `FastqInfo` rather than a raw file, it knows
the sample name and platform without you repeating them. Because the
reference database is a pinned external dependency, swapping to a new
SILVA release changes exactly one line, and Bazel re-runs classification
for every sample while leaving QC and trimming untouched.

For the common case, the planned `microbiome_16s_pipeline` macro expands
to all of the above:

```python
load("@rules_bio//bio:defs.bzl", "microbiome_16s_pipeline")

microbiome_16s_pipeline(        # planned
    name = "study",
    samples = glob(["reads/*.fastq"]),
    db = "@silva//:138",
)
```

## Toolchains

Analysis rules never call tools from `PATH`. They resolve them through
Bazel toolchains, so every machine runs the same pinned binary.

| Tool | Version | How it is provided | Used by |
|---|---|---|---|
| minimap2 | 2.31 | Built from the pinned source release on every platform | `classify_16s` |
| seqkit | 2.14.0 | Prebuilt binary for macOS and Linux on arm64 and x86_64, each pinned by SHA-256 | Not used yet. `trim_reads` uses its own Python tool because `seqkit amplicon` can't combine degenerate primers with mismatches |
| Python | from `rules_python` | Hermetic interpreter | `fastq_qc` |

minimap2 only publishes a prebuilt binary for x86_64 Linux, so it is
compiled from source. On arm64 it uses the upstream NEON code path, and on
x86_64 it uses the portable SSE2 code path.

Rules request a tool by toolchain type:

```python
def _impl(ctx):
    minimap2 = ctx.toolchains["@rules_bio//bio/toolchains:minimap2_toolchain_type"]
    ctx.actions.run(
        executable = minimap2.executable,
        tools = [minimap2.files_to_run],
        ...
    )

my_rule = rule(
    implementation = _impl,
    toolchains = ["@rules_bio//bio/toolchains:minimap2_toolchain_type"],
)
```

To upgrade a tool, change its version and hash in `MODULE.bazel` and
update `tests/expected_tool_versions.txt`. A wrong hash fails the fetch.

## Usage

In MODULE.bazel:

```python
bazel_dep(name = "rules_bio", version = "0.0.1")
```

In a BUILD.bazel file:

```python
load("@rules_bio//bio:defs.bzl", "fastq_qc")

fastq_qc(
    name = "sample1_qc",
    fastq = "sample1.fastq",
    platform = "illumina",
)
```

Then:

```
bazel build //:sample1_qc
cat bazel-bin/sample1_qc_qc.txt
```

## Development

```
bazel test //tests/...
```

The `tests/` directory runs `fastq_qc` on a tiny two-read FASTQ and checks
the report against a golden file with `golden_output_test`. It also
checks `taxonomy_db` and `silva_taxonomy_db` against small mock
databases, checks that `ClassificationInfo` carries its fields through
using a mock assignments table, and runs `trim_reads` on mock V3-V4 amplicons
(`tests/amplicons.fastq`) covering reverse-strand reads, primer errors,
missing primers, low-quality tails and length filtering. The expected
trimming outputs were built from the known inserts, not from the
trimmer's own output. `classify_16s` is checked against a synthetic
database with near-identical species, references tied on identical
sequences, and reads that fail on identity, on coverage, or align
nowhere. `abundance_table` is checked on two mock samples
with known compositions, at species, genus and phylum rank and as
proportions, against tables written by hand. Ranks are checked on a
database with lineages of 3, 5, 7 and 10 levels and a ranks file
(`tests/make_ranked_fixtures.py`): `classify_16s` must report the
database's rank, not the depth, and `abundance_table` must cut at the
right level. Two more tests check the errors for a deep lineage with no
ranks file and for a ranks file with a missing level. None of these tests
need the network.

`examples/silva` fetches the real SILVA 138.2 database (about 200 MB) and
checks the resulting provider and a per-domain sequence count. Its
targets are tagged `manual`, which `//examples/...` patterns skip, so name
them explicitly:

```
bazel test //examples/silva:silva_provider_test //examples/silva:silva_summary_test
```

## License

Apache 2.0
