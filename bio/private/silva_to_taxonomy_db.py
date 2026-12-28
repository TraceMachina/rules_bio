"""Splits a SILVA FASTA export into a sequences FASTA and a taxonomy TSV.

SILVA headers carry the lineage after the sequence ID:

    >AB000106.1.1343 Bacteria;Pseudomonadota;...;Escherichia coli

and sequences are RNA (U, not T). The outputs are what TaxonomyDbInfo
expects: a gzipped FASTA with ID-only headers and DNA bases, and a TSV of
ID, then lineage. Output is byte-identical across runs.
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


def main(src, sequences_out, taxonomy_out):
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
