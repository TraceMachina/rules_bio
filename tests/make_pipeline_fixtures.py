"""Writes the microbiome_16s_pipeline fixtures. Checked in, with its outputs.

    python3 tests/make_pipeline_fixtures.py     (from the repository root)

Two samples are built from the reads in classify_reads_illumina.fastq,
whose correct calls against classify_db are already established (see the
classify_16s tests). Each read is wrapped in the V3-V4 primers, as it
would come off the sequencer, so the pipeline has to trim before it can
classify.

    pond_water.fastq                         call after the pipeline
      3 x alpha_exact                        Genusa alpha
      1 x far_exact                          Genusf far
      1 x far_exact, reverse-complemented    Genusf far (trimming re-orients it)
      1 x gamma_delta_tie                    genus Genusg only
      1 x random                             unclassified
      1 x alpha_exact without primers        dropped by trimming, not counted

    soil.fastq
      2 x far_exact                          Genusf far
      1 x beta_one_mismatch                  Genusa beta
      1 x low_identity                       unclassified
      2 x random                             unclassified

expected_pipeline.tsv is written by hand from this table, not by this
script.
"""

FORWARD = "CCTACGGGAGGCAGCAG"  # 341F, CCTACGGGNGGCWGCAG with N=A, W=A
REVERSE = "GACTACAAGGGTATCTAATCC"  # 805R, GACTACHVGGGTATCTAATCC with H=A, V=A
COMPLEMENT = str.maketrans("ACGT", "TGCA")


def reverse_complement(seq):
    return seq.translate(COMPLEMENT)[::-1]


def main():
    lines = open("tests/classify_reads_illumina.fastq").read().split("\n")
    inserts = {lines[i][1:].split()[0]: lines[i + 1] for i in range(0, len(lines) - 3, 4)}

    def amplicon(name):
        return FORWARD + inserts[name] + reverse_complement(REVERSE)

    samples = {
        "pond_water": [
            ("alpha_1", amplicon("alpha_exact")),
            ("alpha_2", amplicon("alpha_exact")),
            ("alpha_3", amplicon("alpha_exact")),
            ("far_1", amplicon("far_exact")),
            ("far_flipped", reverse_complement(amplicon("far_exact"))),
            ("tie_1", amplicon("gamma_delta_tie")),
            ("random_1", amplicon("random")),
            ("alpha_no_primers", inserts["alpha_exact"]),
        ],
        "soil": [
            ("far_1", amplicon("far_exact")),
            ("far_2", amplicon("far_exact")),
            ("beta_1", amplicon("beta_one_mismatch")),
            ("low_identity_1", amplicon("low_identity")),
            ("random_1", amplicon("random")),
            ("random_2", amplicon("random")),
        ],
    }
    for sample, reads in samples.items():
        with open("tests/pipeline/%s.fastq" % sample, "w") as out:
            for name, seq in reads:
                out.write("@%s\n%s\n+\n%s\n" % (name, seq, "I" * len(seq)))


if __name__ == "__main__":
    main()
