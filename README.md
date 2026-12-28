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
| `trim_reads` | Primer, quality and length trimming | in review |
| `classify_16s` | Assigns a taxon to every read by aligning it to a 16S database | in review |
| `abundance_table` | Per-sample taxon abundance table | planned |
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
| `rank` | Deepest rank assigned: `domain`, `phylum`, `class`, `order`, `family`, `genus`, `species`, or `unclassified` |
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
   database with base-level alignment (`-c`), keeping up to
   `max_secondary` secondary hits (`-N 500` by default). The preset follows `FastqInfo.platform`: `-x sr` for
   Illumina, `-x map-ont` for Nanopore.
2. **Filter.** Hits must reach `min_identity` (matching bases over the
   alignment length) and `min_coverage` (fraction of the read aligned).
   The coverage check stops a chimeric read from being called on the
   strength of a short perfect match.
3. **Resolve ties.** 16S genes are often identical across closely
   related species. When several references share the best alignment
   score, the read gets the **lowest common ancestor** of their lineages,
   e.g. the genus instead of an arbitrary species.
4. **Guard against cut-off ties.** minimap2 reports at most
   `max_secondary` secondary hits per read. A read that reaches that cap
   may have lost references tied with its best hit, so the tie in step 3
   may be incomplete. Such a read is never called at species: its taxon
   stops at genus. See [Reads that reach the cap](#reads-that-reach-the-cap).

Reads with no qualifying hit are reported as `unclassified`. The output
`<name>_assignments.tsv` is in the `ClassificationInfo` format, with
`confidence` set to the best hit's identity, and `database` recorded as
`"<name> <version>"`. The raw PAF alignments are in the `alignments`
output group.

| Attribute | Default | Meaning |
|---|---|---|
| `min_identity` | `"0.97"` Illumina, `"0.90"` Nanopore | Minimum alignment identity, 0 to 1 |
| `min_coverage` | `"0.8"` | Minimum fraction of the read that must align, 0 to 1 |
| `max_secondary` | `500` | Most secondary alignments minimap2 keeps per read (its `-N`) |
| `max_seed_occurrences` | `10000` Illumina, minimap2's own Nanopore | Seeds found in more references than this are ignored (minimap2's `-f`). See [Reads from crowded parts of the database](#reads-from-crowded-parts-of-the-database) |

The first two are strings because Bazel has no float attribute type.
They are checked at analysis time.

Ranks come from position in the lineage: `domain`, `phylum`, `class`,
`order`, `family`, `genus`, `species`. Lineages deeper than seven levels,
such as some eukaryotes in SILVA, report their deepest levels as
`species`.

Alignment and assignment are separate actions. Changing only the taxonomy
file re-runs just the assignment step. Changing the reference sequences
re-runs alignment too. QC and trimming are untouched either way.

#### Reads from crowded parts of the database

To find where a read might align, minimap2 looks up short stretches of
it, called seeds, in the database. A seed that occurs in very many
references says little about where the read belongs and is slow to
follow up, so minimap2 ignores seeds above a limit. Its short-read preset
fixes that limit at 1,000, with one retry at 5,000.

A 16S database breaks that assumption. SILVA 138.2 holds 20,870
Enterobacteriaceae references, and long stretches of the gene are
identical across thousands of them. Every seed of an *E. coli* read is
over the limit, all of them are ignored, and the read gets no alignment.
It would be reported as `unclassified`, with no warning, and the
organisms with the most references would be the ones under-counted.

So `classify_16s` sets the limit itself: `max_seed_occurrences`, 10,000
for Illumina. On two MiSeq runs of the ZymoBIOMICS mock community against
SILVA 138.2:

| Run | Reads | Unclassified at 1,000 | Unclassified at 10,000 | Alignment time |
|---|---|---|---|---|
| SRR12538887 (V3-V4) | 5,136 | 1,308 | 100 | 6.6 s to 13.2 s |
| SRR16961583 (V4-V5) | 4,960 | 1,815 | 300 | 7.0 s to 18.3 s |

The reads that came back are almost all *Escherichia*, *Salmonella* and,
in the second run, *Staphylococcus*. Raising the limit further recovers
at most four more reads per run and costs much more: 50,000 took 60 to 75
seconds.

10,000 was chosen on SILVA. A much larger database may need a higher
value, and a read whose seeds are all above the limit is still dropped
silently. For Nanopore, minimap2 works the limit out from the index
(11,256 on SILVA), and `classify_16s` leaves that alone.

#### Reads that reach the cap

Reference databases hold many identical 16S sequences, often from
different species. If a read ties more references than minimap2 reports,
the ones left out are not seen, and the ones that remain can all belong
to one species by chance. Without a guard the read would then be called
at species when only the genus is known.

So a read that reaches the cap is held at genus, and the assignment step
prints how many reads that affected:

```
classify_16s: 1 classified read(s) reached the cap of 500 secondary alignments,
so their tied references may be incomplete. 1 of them would have been called
at species and are reported at genus instead. Raise max_secondary to resolve them.
```

Two things to know:

- **The genus is not guaranteed either.** It is the lowest common
  ancestor of the references that were reported. Left-out references
  could in principle belong to another genus. Raise `max_secondary` if
  the message appears for many reads.
- **Reaching the cap is detected from a second minimap2 run.** minimap2
  applies the cap to candidate chains, before base-level alignment, and
  afterwards drops aligned hits that score too low. A read can therefore
  lose candidates to the cap and still show fewer than `max_secondary`
  secondaries in its alignments. `classify_16s` runs the same mapping
  once more without `-c` (action `Minimap2Chain`), which writes the
  chains as the cap left them, and treats a read as capped if either
  output has `max_secondary` secondary records for it. The extra run
  skips base-level alignment but loads or builds the index again.

On the Nanopore run SRR37290071 against SILVA 138.2 NR99, one of 239
aligned reads reached the default cap of 500. With `max_secondary = 50`,
18 reads reached it, and counting secondaries in the alignments alone
would have found only 11 of them. Alignment took the same time at either
setting.

Illumina reads reach the cap far more often, because short accurate reads
tie many more references. On forward reads of SRR12538887 (MiSeq V3-V4,
ZymoBIOMICS mock community, 5,136 reads), 1,316 reads reached the default
cap of 500, and it took a cap of 5,000 to bring that down to 7. Alignment
took 2.8 s, 6.4 s and 16.4 s at caps of 50, 500 and 5,000, and the
alignment file grew from 29 MB to 608 MB. Those figures leave out 899
reads that minimap2's `-x sr` preset did not align at all, mostly
*Escherichia* and *Salmonella*, which tie the most references.

If the `TaxonomyDbInfo` has a prebuilt `index` (`.mmi`), minimap2 uses
it. Otherwise it indexes `sequences` in memory on each run. For SILVA
138.2 NR99 (510,495 sequences), indexing plus aligning 423 Nanopore reads
took about 14 seconds and 4.6 GB of memory on an Apple M-series laptop.

With SILVA, many references end in placeholder organism names such as
`uncultured bacterium`, and reads matching them are reported at
`species` rank. Treat those as genus-level calls.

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

abundance_table(                # planned
    name = "all_samples",
    srcs = [":sample1_taxa", ":sample2_taxa"],   # ClassificationInfo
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
checks that `ClassificationInfo` carries its fields through, using a mock
assignments table, and runs `trim_reads` on mock V3-V4 amplicons
(`tests/amplicons.fastq`) covering reverse-strand reads, primer errors,
missing primers, low-quality tails and length filtering. The expected
trimming outputs were built from the known inserts, not from the
trimmer's own output. `classify_16s` is checked against a synthetic
database with near-identical species, references tied on identical
sequences, and reads that fail on identity, on coverage, or align
nowhere. A second database holds more identical references than minimap2
reports per read, to check that such reads stop at genus
(`tests/make_classify_ties_fixtures.py` writes those fixtures and their
expected output from the known layout). Detection of the cap itself is
checked on hand-written PAF files. A third database, written by a genrule
because it has 5,200 identical references, checks that an Illumina read
from a crowded part of the database is still classified.

## License

Apache 2.0
