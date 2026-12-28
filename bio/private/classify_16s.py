"""Turns minimap2 PAF alignments into per-read taxonomic assignments.

For each read in the FASTQ, in input order:

1. Keep alignments with identity >= --min_identity and query coverage
   >= --min_coverage. Identity is matching bases / alignment block length
   (PAF columns 10 and 11, accurate with minimap2 -c). Coverage is the
   aligned fraction of the read.
2. Among those, keep the alignments with the highest alignment score
   (AS tag). 16S references are often identical or nearly so across
   species, so ties are common.
3. Assign the lowest common ancestor of the tied references' lineages.

The rank of that ancestor comes from the database, not from how deep it
is. With --ranks, a TSV of lineage prefix to rank, the ancestor's rank is
looked up there. The last level of a reference's lineage is its organism
name, which the ranks file does not list, and is reported as `species`.
Without --ranks, lineages are read by position: domain, phylum, class,
order, family, genus, species. A lineage deeper than that is refused,
because its ranks cannot be known.

Reads with no qualifying alignment, or whose tied hits share no lineage
at all, are unclassified. Output follows ClassificationInfo's assignments
format.
"""

import argparse
import gzip

RANKS = ["domain", "phylum", "class", "order", "family", "genus", "species"]


def read_ids(path):
    """Yields read IDs in file order: the header up to the first whitespace."""
    with open(path, "rb") as f:
        gz = f.read(2) == b"\x1f\x8b"
    with (gzip.open(path, "rt", encoding="utf-8") if gz else open(path, encoding="utf-8")) as f:
        for i, line in enumerate(f):
            if i % 4 == 0:
                if not line.startswith("@"):
                    raise SystemExit(f"{path}: line {i + 1} is not a FASTQ header")
                fields = line[1:].split()
                yield fields[0] if fields else ""


def read_ranks(path):
    """Returns {lineage prefix: rank} from a 'prefix<TAB>rank' file."""
    ranks = {}
    with open(path, encoding="utf-8") as f:
        for lineno, line in enumerate(f, 1):
            line = line.rstrip("\r\n")
            if not line:
                continue
            prefix, sep, rank = line.partition("\t")
            if not sep or not prefix or not rank:
                raise SystemExit(f"{path}:{lineno}: expected 'lineage prefix<TAB>rank'")
            ranks[";".join(t.strip() for t in prefix.split(";") if t.strip())] = rank.strip()
    return ranks


def read_taxonomy(path, ranks, ranks_path):
    """Returns {sequence id: [levels]}, refusing lineages whose ranks are unknown."""
    lineages = {}
    known = set()  # parent prefixes already checked against the ranks file
    with open(path, encoding="utf-8") as f:
        for lineno, line in enumerate(f, 1):
            line = line.rstrip("\r\n")
            if not line:
                continue
            seq_id, sep, lineage = line.partition("\t")
            if not sep:
                raise SystemExit(f"{path}:{lineno}: expected 'id<TAB>lineage'")
            levels = [t.strip() for t in lineage.split(";") if t.strip()]
            if ranks is None:
                if len(levels) > len(RANKS):
                    raise SystemExit(
                        f"{path}:{lineno}: lineage of {seq_id} has {len(levels)} levels. Without a ranks "
                        f"file a lineage can have at most {len(RANKS)} ({', '.join(RANKS)}). "
                        "Give the database a ranks file."
                    )
            elif ";".join(levels[:-1]) not in known:
                # Every level above the last must have a rank. The last is
                # the organism name, which ranks files do not list.
                for depth in range(1, len(levels)):
                    prefix = ";".join(levels[:depth])
                    if prefix not in ranks:
                        raise SystemExit(
                            f'{path}:{lineno}: no rank for "{prefix}" in {ranks_path}. '
                            "Every level above the last one needs a rank."
                        )
                known.add(";".join(levels[:-1]))
            lineages[seq_id] = levels
    return lineages


def rank_of(levels, ranks):
    """Rank of a lineage prefix. `levels` is never empty."""
    if ranks is None:
        return RANKS[len(levels) - 1]

    # Prefixes above an organism name were all checked to be in the ranks
    # file, so one that is missing is a reference's full lineage.
    return ranks.get(";".join(levels), "species")


def read_alignments(path, min_identity, min_coverage):
    """Returns {read_id: [(score, identity, target)]} for qualifying hits."""
    hits = {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            cols = line.rstrip("\n").split("\t")
            qname, qlen, qstart, qend = cols[0], int(cols[1]), int(cols[2]), int(cols[3])
            target, matches, block = cols[5], int(cols[9]), int(cols[10])
            score = None
            for tag in cols[12:]:
                if tag.startswith("AS:i:"):
                    score = int(tag[5:])
            if score is None:
                raise SystemExit(f"{path}: alignment without AS tag; run minimap2 with -c")
            identity = matches / block if block else 0.0
            coverage = (qend - qstart) / qlen if qlen else 0.0
            if identity >= min_identity and coverage >= min_coverage:
                hits.setdefault(qname, []).append((score, identity, target))
    return hits


def lowest_common_ancestor(lineages):
    common = []
    for levels in zip(*lineages):
        if len(set(levels)) != 1:
            break
        common.append(levels[0])
    return common


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--reads", required=True)
    ap.add_argument("--paf", required=True)
    ap.add_argument("--taxonomy", required=True)
    ap.add_argument("--ranks", help="TSV of lineage prefix to rank; without it lineages are read by position")
    ap.add_argument("--output", required=True)
    ap.add_argument("--min_identity", type=float, required=True)
    ap.add_argument("--min_coverage", type=float, required=True)
    args = ap.parse_args()

    ranks = read_ranks(args.ranks) if args.ranks else None
    lineages = read_taxonomy(args.taxonomy, ranks, args.ranks)
    hits = read_alignments(args.paf, args.min_identity, args.min_coverage)

    with open(args.output, "w", encoding="utf-8") as out:
        out.write("read_id\ttaxon\trank\tconfidence\n")
        for read_id in read_ids(args.reads):
            taxon, rank, confidence = "unclassified", "unclassified", "0"
            read_hits = hits.get(read_id)
            if read_hits:
                best = max(score for score, _, _ in read_hits)
                tied = [(identity, target) for score, identity, target in read_hits if score == best]
                missing = sorted({t for _, t in tied if t not in lineages})
                if missing:
                    raise SystemExit(f"{args.taxonomy}: no lineage for reference(s) {', '.join(missing)}")
                common = lowest_common_ancestor([lineages[t] for _, t in tied])
                if common:
                    taxon = ";".join(common)
                    rank = rank_of(common, ranks)
                    confidence = f"{max(identity for identity, _ in tied):.4f}"
            out.write(f"{read_id}\t{taxon}\t{rank}\t{confidence}\n")


if __name__ == "__main__":
    main()
