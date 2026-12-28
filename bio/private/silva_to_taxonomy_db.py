"""Splits a SILVA FASTA export into a sequences FASTA and a taxonomy TSV.

SILVA headers carry the lineage after the sequence ID:

    >AB000106.1.1343 Bacteria;Pseudomonadota;...;Escherichia coli

and sequences are RNA (U, not T). The outputs are what TaxonomyDbInfo
expects: a gzipped FASTA with ID-only headers and DNA bases, and a TSV of
ID, then lineage. Output is byte-identical across runs.

Lineages are not all seven levels deep, so the rank of a level cannot be
counted. SILVA publishes the rank of every lineage path in a separate
table, tax_slv_ssu_<version>.txt:

    Bacteria;Pseudomonadota;<TAB>2379<TAB>phylum<TAB><TAB>138

Given that table, a third output maps each path to its rank, which is the
TaxonomyDbInfo ranks file. Every level above a sequence's organism name
must be in the table.
"""

import gzip
import sys

_RNA_TO_DNA = str.maketrans("Uu", "Tt")


def _open_text(path):
    with open(path, "rb") as f:
        magic = f.read(2)
    if magic == b"\x1f\x8b":
        return gzip.open(path, "rt", encoding="utf-8")
    return open(path, encoding="utf-8")


def _convert_ranks(src, ranks_out):
    """Writes 'path<TAB>rank' and returns the set of paths."""
    paths = set()
    with _open_text(src) as fin, open(ranks_out, "w", encoding="utf-8") as out:
        for lineno, line in enumerate(fin, 1):
            line = line.rstrip("\r\n")
            if not line:
                continue
            cols = line.split("\t")
            path = cols[0].rstrip(";")
            if len(cols) < 3 or not path or not cols[2]:
                sys.exit(f"{src}:{lineno}: expected 'path;<TAB>id<TAB>rank': {line!r}")
            if path in paths:
                sys.exit(f"{src}:{lineno}: duplicate path {path!r}")
            paths.add(path)
            out.write(f"{path}\t{cols[2]}\n")
    if not paths:
        sys.exit(f"{src}: no ranks found")
    return paths


def main(src, sequences_out, taxonomy_out, ranks_src=None, ranks_out=None):
    ranked = _convert_ranks(ranks_src, ranks_out) if ranks_src else None
    checked = set()
    seen = set()
    with _open_text(src) as fin, \
            open(sequences_out, "wb") as raw, \
            gzip.GzipFile(filename="", mode="wb", fileobj=raw, mtime=0, compresslevel=6) as seqs, \
            open(taxonomy_out, "w", encoding="utf-8") as tax:
        for lineno, line in enumerate(fin, 1):
            line = line.rstrip("\r\n")
            if line.startswith(">"):
                seq_id, _, lineage = line[1:].partition(" ")
                lineage = lineage.strip()
                if not seq_id or not lineage:
                    sys.exit(f"{src}:{lineno}: header has no lineage: {line!r}")
                if seq_id in seen:
                    sys.exit(f"{src}:{lineno}: duplicate sequence ID {seq_id!r}")
                seen.add(seq_id)
                parent = lineage.rpartition(";")[0]
                if ranked is not None and parent not in checked:
                    levels = lineage.split(";")
                    for depth in range(1, len(levels)):
                        path = ";".join(levels[:depth])
                        if path not in ranked:
                            sys.exit(f"{src}:{lineno}: no rank for {path!r} in {ranks_src}")
                    checked.add(parent)
                seqs.write(f">{seq_id}\n".encode())
                tax.write(f"{seq_id}\t{lineage}\n")
            elif line:
                if not seen:
                    sys.exit(f"{src}:{lineno}: sequence before first header")
                seqs.write(line.translate(_RNA_TO_DNA).encode() + b"\n")
    if not seen:
        sys.exit(f"{src}: no sequences found")


if __name__ == "__main__":
    main(*sys.argv[1:])
