"""Writes the classify_16s tie-truncation fixtures and their expected outputs.

Run from the repository root to regenerate:

    python3 tests/make_classify_ties_fixtures.py

classify_16s asks minimap2 for at most `max_secondary` secondary
alignments per read (50 by default), so a read sees at most 51 references.
These fixtures put more identical references than that in the database.

| References              | Sequence | Lineage ends in          |
|-------------------------|----------|--------------------------|
| mixed_a_00 .. mixed_a_99 | MIXED    | Genust;Genust alpha      |
| mixed_b_1                | MIXED    | Genust;Genust beta       |
| same_00 .. same_51       | SAME     | Genusu;Genusu gamma      |
| solo_1                   | SOLO     | Genusv;Genusv delta      |

Every read is an exact 250-base copy of part of one sequence, so its true
placement is known without running an aligner:

- mixed_*: ties 101 references from two species of Genust. The right call
  is genus. Only 51 of the 101 can be reported at the default cap, and
  whenever the one `beta` reference is among those left out, an unguarded
  classifier calls the read Genust alpha.
- same_*: ties 52 references that are all Genusu gamma. With the default
  cap the classifier cannot know the 52nd reference agrees, so it must
  stop at genus. With the cap raised above 52 it can call the species.
- solo_*: one reference, far below any cap. Species.

The expected files are written from that table, not from classify_16s.
"""

import os
import random

HERE = os.path.dirname(os.path.abspath(__file__))
REF_LENGTH = 320
READ_LENGTH = 250
PREFIX = "Bacteria;Phylumt;Classt;Ordert;Familyt"

# (id prefix, count, sequence key, genus, species)
GROUPS = [
    ("mixed_a", 100, "MIXED", "Genust", "Genust alpha"),
    ("mixed_b", 1, "MIXED", "Genust", "Genust beta"),
    ("same", 52, "SAME", "Genusu", "Genusu gamma"),
    ("solo", 1, "SOLO", "Genusv", "Genusv delta"),
]

# (read id prefix, sequence key, start offsets)
READS = [
    ("mixed", "MIXED", [0, 14, 28, 42, 56, 70]),
    ("same", "SAME", [0, 35, 70]),
    ("solo", "SOLO", [0, 70]),
]

GENUS = PREFIX + ";%s"

# What each read must be called as, per sequence key, with the default cap
# and with the cap raised to 100.
EXPECTED = {
    "MIXED": (GENUS % "Genust", GENUS % "Genust"),
    "SAME": (GENUS % "Genusu", GENUS % "Genusu;Genusu gamma"),
    "SOLO": (GENUS % "Genusv;Genusv delta", GENUS % "Genusv;Genusv delta"),
}


def main():
    rng = random.Random(1616)
    sequences = {key: "".join(rng.choice("ACGT") for _ in range(REF_LENGTH)) for key in ["MIXED", "SAME", "SOLO"]}

    with open(os.path.join(HERE, "classify_ties_db.fasta"), "w") as fasta, \
            open(os.path.join(HERE, "classify_ties_db_taxonomy.tsv"), "w") as taxonomy:
        for prefix, count, key, genus, species in GROUPS:
            for i in range(count):
                ref_id = "%s_%02d" % (prefix, i) if count > 1 else "%s_1" % prefix
                fasta.write(">%s\n%s\n" % (ref_id, sequences[key]))
                taxonomy.write("%s\t%s;%s\n" % (ref_id, GENUS % genus, species))

    rows = []
    with open(os.path.join(HERE, "classify_ties_reads.fastq"), "w") as fastq:
        for prefix, key, starts in READS:
            for start in starts:
                read_id = "%s_%03d" % (prefix, start)
                read = sequences[key][start:start + READ_LENGTH]
                assert len(read) == READ_LENGTH
                fastq.write("@%s exact copy\n%s\n+\n%s\n" % (read_id, read, "I" * READ_LENGTH))
                rows.append((read_id, key))

    for column, name in enumerate(["expected_classify_ties_default.tsv", "expected_classify_ties_raised.tsv"]):
        with open(os.path.join(HERE, name), "w") as out:
            out.write("read_id\ttaxon\trank\tconfidence\n")
            for read_id, key in rows:
                taxon = EXPECTED[key][column]
                rank = "species" if taxon.count(";") == 6 else "genus"
                out.write("%s\t%s\t%s\t1.0000\n" % (read_id, taxon, rank))


if __name__ == "__main__":
    main()
