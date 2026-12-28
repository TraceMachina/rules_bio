"""Writes the rank fixtures for classify_16s and their expected output.

Run from the repository root to regenerate:

    python3 tests/make_ranked_fixtures.py

The database mixes lineages of 3, 5, 7 and 10 levels, as SILVA does for
eukaryotes, and comes with a ranks file naming the rank of every level
above the organism name. Counting levels gives the wrong rank for most of
these, so the expected ranks below are written out by hand from the
lineages, not computed from their depth.

Every reference has its own random sequence, except where two share one
on purpose. Every read is an exact 250-base copy of part of a reference,
so its true placement is known without running an aligner.
"""

import os
import random

HERE = os.path.dirname(os.path.abspath(__file__))
REF_LENGTH = 400
READ_LENGTH = 250

DEEP = "Eukaryota;Cladey;Kingdomy;Phylumy;Classy;Subclassy"

# Rank of every level above the organism names.
RANKS = [
    ("Bacteria", "domain"),
    ("Bacteria;Phylumb", "phylum"),
    ("Bacteria;Phylumb;Classb", "class"),
    ("Bacteria;Phylumb;Classb;Orderb", "order"),
    ("Bacteria;Phylumb;Classb;Orderb;Familyb", "family"),
    ("Bacteria;Phylumb;Classb;Orderb;Familyb;Genusb", "genus"),
    ("Eukaryota", "domain"),
    ("Eukaryota;Cladex", "major_clade"),
    ("Eukaryota;Phylumh", "phylum"),
    ("Eukaryota;Phylumh;Classh", "class"),
    ("Eukaryota;Phylumh;Classh;Genush", "genus"),
    ("Eukaryota;Cladey", "major_clade"),
    ("Eukaryota;Cladey;Kingdomy", "kingdom"),
    ("Eukaryota;Cladey;Kingdomy;Phylumy", "phylum"),
    ("Eukaryota;Cladey;Kingdomy;Phylumy;Classy", "class"),
    (DEEP, "subclass"),
    (DEEP + ";Ordery", "order"),
    (DEEP + ";Ordery;Familyy", "family"),
    (DEEP + ";Ordery;Familyy;Genusy", "genus"),
    (DEEP + ";Orderp", "order"),
    (DEEP + ";Orderp;Familyp", "family"),
    (DEEP + ";Orderp;Familyp;Genusp", "genus"),
    (DEEP + ";Orderq", "order"),
    (DEEP + ";Orderq;Familyq", "family"),
    (DEEP + ";Orderq;Familyq;Genusq", "genus"),
]

# (reference id, sequence key, lineage)
REFERENCES = [
    ("bact_1", "BACT", "Bacteria;Phylumb;Classb;Orderb;Familyb;Genusb;Genusb unus"),
    ("short_1", "SHORT", "Eukaryota;Cladex;Shortus minimus"),
    ("five_1", "FIVE", "Eukaryota;Phylumh;Classh;Genush;Genush globosa"),
    ("deep_a", "DEEP_A", DEEP + ";Ordery;Familyy;Genusy;Genusy longus"),
    ("deep_b", "ORDERS", DEEP + ";Orderp;Familyp;Genusp;Genusp primus"),
    ("deep_c", "ORDERS", DEEP + ";Orderq;Familyq;Genusq;Genusq alter"),
    ("deep_d", "SPECIES", DEEP + ";Ordery;Familyy;Genusy;Genusy secundus"),
    ("deep_e", "SPECIES", DEEP + ";Ordery;Familyy;Genusy;Genusy tertius"),
]

# (read id, sequence key or None for a random read, expected taxon, expected rank)
READS = [
    # Seven levels: position and rank agree.
    ("seven_levels", "BACT", "Bacteria;Phylumb;Classb;Orderb;Familyb;Genusb;Genusb unus", "species"),
    # Three levels. Counting them would say "class".
    ("three_levels", "SHORT", "Eukaryota;Cladex;Shortus minimus", "species"),
    # Five levels. Counting them would say "family".
    ("five_levels", "FIVE", "Eukaryota;Phylumh;Classh;Genush;Genush globosa", "species"),
    # Ten levels, one reference.
    ("ten_levels", "DEEP_A", DEEP + ";Ordery;Familyy;Genusy;Genusy longus", "species"),
    # Tied between two orders: the common ancestor is level six, a
    # subclass. Counting levels would say "genus".
    ("tie_at_subclass", "ORDERS", DEEP, "subclass"),
    # Tied between two species of one genus, at level nine. Counting
    # levels would say "species".
    ("tie_at_genus", "SPECIES", DEEP + ";Ordery;Familyy;Genusy", "genus"),
    ("random", None, "unclassified", "unclassified"),
]


def main():
    rng = random.Random(2626)

    def sequence(length):
        return "".join(rng.choice("ACGT") for _ in range(length))

    sequences = {}
    for _, key, _ in REFERENCES:
        if key not in sequences:
            sequences[key] = sequence(REF_LENGTH)

    with open(os.path.join(HERE, "ranked_db.fasta"), "w") as fasta, \
            open(os.path.join(HERE, "ranked_db_taxonomy.tsv"), "w") as taxonomy:
        for ref_id, key, lineage in REFERENCES:
            fasta.write(">%s\n%s\n" % (ref_id, sequences[key]))
            taxonomy.write("%s\t%s\n" % (ref_id, lineage))

    with open(os.path.join(HERE, "ranked_db_ranks.tsv"), "w") as ranks:
        for path, rank in RANKS:
            ranks.write("%s\t%s\n" % (path, rank))

    with open(os.path.join(HERE, "ranked_reads.fastq"), "w") as fastq, \
            open(os.path.join(HERE, "expected_classify_ranked.tsv"), "w") as expected:
        expected.write("read_id\ttaxon\trank\tconfidence\n")
        for read_id, key, taxon, rank in READS:
            read = sequences[key][75:75 + READ_LENGTH] if key else sequence(READ_LENGTH)
            fastq.write("@%s\n%s\n+\n%s\n" % (read_id, read, "I" * READ_LENGTH))
            expected.write("%s\t%s\t%s\t%s\n" % (read_id, taxon, rank, "1.0000" if key else "0"))


if __name__ == "__main__":
    main()
