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
   Its depth gives the rank: domain, phylum, class, order, family,
   genus, species (deeper levels count as species).

4. If the read reached minimap2's cap on secondary alignments
   (--max_secondary, its -N), references tied with the best one may have
   been left out, so the tied set seen here may be incomplete. Such a
   read is never reported at species: its taxon is cut back to genus.

Reads with no qualifying alignment, or whose tied hits share no lineage
at all, are unclassified. Output follows ClassificationInfo's assignments
format.

minimap2 applies the cap to chains before base-level alignment and then
drops aligned hits that score too low, so the alignments alone can show
fewer than the cap for a read that lost candidates to it. --chains is the
same mapping run without -c, which shows the chains as the cap left them.
A read counts as capped if either file has the cap's worth of secondary
records for it.
"""

import argparse
import gzip
import sys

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


def read_taxonomy(path):
    lineages = {}
    with open(path, encoding="utf-8") as f:
        for lineno, line in enumerate(f, 1):
            line = line.rstrip("\r\n")
            if not line:
                continue
            seq_id, sep, lineage = line.partition("\t")
            if not sep:
                raise SystemExit(f"{path}:{lineno}: expected 'id<TAB>lineage'")
            lineages[seq_id] = [t.strip() for t in lineage.split(";") if t.strip()]
    return lineages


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


def capped_reads(paths, max_secondary):
    """Returns the reads with at least max_secondary secondary records in any file."""
    capped = set()
    for path in paths:
        counts = {}
        with open(path, encoding="utf-8") as f:
            for line in f:
                cols = line.rstrip("\n").split("\t")
                if "tp:A:S" in cols[12:]:
                    counts[cols[0]] = counts.get(cols[0], 0) + 1
        capped.update(read_id for read_id, n in counts.items() if n >= max_secondary)
    return capped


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
    ap.add_argument("--chains", required=True, help="PAF from the same minimap2 run without -c")
    ap.add_argument("--max_secondary", type=int, required=True, help="the -N both minimap2 runs used")
    ap.add_argument("--taxonomy", required=True)
    ap.add_argument("--output", required=True)
    ap.add_argument("--min_identity", type=float, required=True)
    ap.add_argument("--min_coverage", type=float, required=True)
    args = ap.parse_args()

    lineages = read_taxonomy(args.taxonomy)
    hits = read_alignments(args.paf, args.min_identity, args.min_coverage)
    capped = capped_reads([args.chains, args.paf], args.max_secondary)
    genus_depth = RANKS.index("genus") + 1
    reads_capped = held_at_genus = 0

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
                if read_id in capped:
                    reads_capped += 1
                    if len(common) > genus_depth:
                        common = common[:genus_depth]
                        held_at_genus += 1
                if common:
                    taxon = ";".join(common)
                    rank = RANKS[min(len(common), len(RANKS)) - 1]
                    confidence = f"{max(identity for identity, _ in tied):.4f}"
            out.write(f"{read_id}\t{taxon}\t{rank}\t{confidence}\n")

    if held_at_genus:
        print(
            f"classify_16s: {reads_capped} classified read(s) reached the cap of {args.max_secondary} "
            f"secondary alignments, so their tied references may be incomplete. {held_at_genus} of them "
            "would have been called at species and are reported at genus instead. "
            "Raise max_secondary to resolve them.",
            file=sys.stderr,
        )


if __name__ == "__main__":
    main()
