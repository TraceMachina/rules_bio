"""Writes the classify_16s seed-limit fixtures. Run by a genrule, not checked in.

    make_seed_limit_fixtures.py <db.fasta> <taxonomy.tsv> <reads.fastq>

minimap2 ignores seeds that occur in too many references. With its
short-read preset the limits are 1,000 and, on a second attempt, 5,000.
A read whose every seed is over both gets no alignment at all.

The database has 5,200 references with one identical sequence, all
Genusm multus, and one unrelated reference, Genusn solus. Each read is an
exact 250-base copy of part of one of the two sequences:

- crowded: from the sequence shared by 5,200 references. It ties all of
  them, which is more than the default cap of 500 secondary alignments,
  so the right call is the genus, Genusm.
- alone: from the single Genusn solus reference. Species.

The expected file is written by hand from this layout.
"""

import random
import sys

CROWD = 5200
PREFIX = "Bacteria;Phylumm;Classm;Orderm;Familym"


def main(fasta_path, taxonomy_path, reads_path):
    rng = random.Random(3636)
    crowded = "".join(rng.choice("ACGT") for _ in range(300))
    alone = "".join(rng.choice("ACGT") for _ in range(300))
    with open(fasta_path, "w") as fasta, open(taxonomy_path, "w") as taxonomy:
        for i in range(CROWD):
            fasta.write(">crowd_%04d\n%s\n" % (i, crowded))
            taxonomy.write("crowd_%04d\t%s;Genusm;Genusm multus\n" % (i, PREFIX))
        fasta.write(">alone_1\n%s\n" % alone)
        taxonomy.write("alone_1\t%s;Genusn;Genusn solus\n" % PREFIX)
    with open(reads_path, "w") as reads:
        for name, sequence in [("crowded", crowded), ("alone", alone)]:
            reads.write("@%s\n%s\n+\n%s\n" % (name, sequence[25:275], "I" * 250))


if __name__ == "__main__":
    main(*sys.argv[1:])
