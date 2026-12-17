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

So each column sums to the sample's read count, or to 1 with --relative.
Rows are sorted by total count across samples, most abundant first, then
by name, with `unclassified` last.
"""

import argparse

RANKS = ["domain", "phylum", "class", "order", "family", "genus", "species"]
HEADER = ["read_id", "taxon", "rank", "confidence"]


def count(path, depth):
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
    ap.add_argument("--sample", nargs=2, action="append", metavar=("NAME", "ASSIGNMENTS"), required=True)
    args = ap.parse_args()

    depth = RANKS.index(args.rank) + 1
    names = [name for name, _ in args.sample]
    tables = [count(path, depth) for _, path in args.sample]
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
