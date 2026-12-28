"""Combines per-sample assignments into a taxa-by-samples abundance table.

Each input is a ClassificationInfo assignments TSV (read_id, taxon, rank,
confidence). Every read is counted once, in one row:

- `unclassified` for reads that were not classified.
- The read's lineage cut to the requested rank, if it was classified at
  that rank or deeper.
- Its full lineage followed by `;unresolved`, if it was only classified
  above the requested rank, e.g. a genus-level call in a species table.
  These reads are real and placed, just not to the rank asked for, so
  they are kept rather than dropped or folded into `unclassified`.

With --ranks, a TSV of lineage prefix to rank, "the requested rank" is the
level the database gives that rank, wherever it sits in the lineage.
Lineages are not all seven levels deep, so it cannot be found by
counting. A lineage with no level of that rank, such as a genus filed
straight under a class in a family table, is cut just above its first
deeper level and also ends in `;unresolved`. Without --ranks, lineages
are cut by position.

So each column sums to the sample's read count, or to 1 with --relative.
Rows are sorted by total count across samples, most abundant first, then
by name, with `unclassified` last.
"""

import argparse

RANKS = ["domain", "phylum", "class", "order", "family", "genus", "species"]
HEADER = ["read_id", "taxon", "rank", "confidence"]


def read_ranks(path):
    ranks = {}
    with open(path, encoding="utf-8") as f:
        for lineno, line in enumerate(f, 1):
            line = line.rstrip("\r\n")
            if not line:
                continue
            prefix, sep, rank = line.partition("\t")
            if not sep or not prefix or not rank:
                raise SystemExit(f"{path}:{lineno}: expected 'lineage prefix<TAB>rank'")
            ranks[prefix] = rank
    return ranks


def ranked_row(levels, own_rank, wanted, ranks, where):
    """Cuts a lineage at the level whose rank is `wanted`.

    `own_rank` is the rank of the whole lineage, from the assignments
    file. The levels above it are looked up in `ranks`.
    """
    for depth in range(1, len(levels) + 1):
        prefix = ";".join(levels[:depth])
        rank = own_rank if depth == len(levels) else ranks.get(prefix)
        if rank is None:
            raise SystemExit(f'{where}: no rank for "{prefix}" in the ranks file')
        if rank == wanted:
            return prefix
        if rank in RANKS and RANKS.index(rank) > RANKS.index(wanted):
            # Already past the wanted rank without meeting it.
            return ";".join(levels[:depth - 1] + ["unresolved"])
    return ";".join(levels + ["unresolved"])


def count(path, wanted, ranks):
    depth = RANKS.index(wanted) + 1
    counts = {}
    with open(path, encoding="utf-8") as f:
        header = f.readline().rstrip("\r\n").split("\t")
        if header != HEADER:
            raise SystemExit(f"{path}: expected header {chr(9).join(HEADER)!r}, got {chr(9).join(header)!r}")
        for lineno, line in enumerate(f, 2):
            line = line.rstrip("\r\n")
            if not line:
                continue
            cols = line.split("\t")
            if len(cols) != 4:
                raise SystemExit(f"{path}:{lineno}: expected 4 columns, got {len(cols)}")
            taxon, rank = cols[1], cols[2]
            if rank == "unclassified":
                row = "unclassified"
            elif ranks is not None:
                row = ranked_row(taxon.split(";"), rank, wanted, ranks, f"{path}:{lineno}")
            else:
                levels = taxon.split(";")
                row = ";".join(levels[:depth]) if len(levels) >= depth else taxon + ";unresolved"
            counts[row] = counts.get(row, 0) + 1
    return counts


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--rank", choices=RANKS, required=True)
    ap.add_argument("--relative", action="store_true")
    ap.add_argument("--output", required=True)
    ap.add_argument("--ranks", help="TSV of lineage prefix to rank; without it lineages are cut by position")
    ap.add_argument("--sample", nargs=2, action="append", metavar=("NAME", "ASSIGNMENTS"), required=True)
    args = ap.parse_args()

    ranks = read_ranks(args.ranks) if args.ranks else None
    names = [name for name, _ in args.sample]
    tables = [count(path, args.rank, ranks) for _, path in args.sample]
    totals = [sum(t.values()) for t in tables]

    rows = set().union(*tables)
    def order(row):
        return (row == "unclassified", -sum(t.get(row, 0) for t in tables), row)

    with open(args.output, "w", encoding="utf-8") as out:
        out.write("\t".join(["taxon"] + names) + "\n")
        for row in sorted(rows, key=order):
            cells = []
            for table, total in zip(tables, totals):
                n = table.get(row, 0)
                if args.relative:
                    cells.append(f"{n / total:.6f}" if total else "0.000000")
                else:
                    cells.append(str(n))
            out.write("\t".join([row] + cells) + "\n")


if __name__ == "__main__":
    main()
