"""Removes PCR primers and low-quality ends from FASTQ reads.

For each read:

1. Primers. The forward primer is searched near the 5' end and the reverse
   complement of the reverse primer near the 3' end, allowing up to
   `max_primer_errors` edits (mismatches, insertions or deletions).
   IUPAC degenerate bases in primers are honoured. If the primers are not
   found on the read as given, the reverse complement is tried, and reads
   that match that way are written in the forward orientation. Everything
   up to and including each primer is removed. Reads missing any supplied
   primer are dropped.
2. Quality. Low-quality bases are trimmed from both ends with the same
   running-sum algorithm as BWA and cutadapt.
3. Length. Reads outside [min_length, max_length] are dropped.

Writes the kept reads as FASTQ and a TSV report of read counts.
"""

import argparse
import gzip

_IUPAC = {
    "A": "A", "C": "C", "G": "G", "T": "T", "U": "T",
    "R": "AG", "Y": "CT", "S": "CG", "W": "AT", "K": "GT", "M": "AC",
    "B": "CGT", "D": "AGT", "H": "ACT", "V": "ACG", "N": "ACGT",
}
_COMPLEMENT = str.maketrans("ACGTURYSWKMBDHVNacgtn", "TGCAAYRSWMKVHDBNtgcan")


def reverse_complement(seq):
    return seq.translate(_COMPLEMENT)[::-1]


class Primer:
    """A primer compiled for Myers' bit-parallel approximate search."""

    def __init__(self, seq):
        seq = seq.upper()
        for base in seq:
            if base not in _IUPAC:
                raise ValueError(f"invalid base {base!r} in primer {seq!r}")
        self.seq = seq
        self.length = len(seq)
        self._peq = {}
        for base in "ACGT":
            bits = 0
            for i, p in enumerate(seq):
                if base in _IUPAC[p]:
                    bits |= 1 << i
            self._peq[base] = bits

    def best_end(self, text):
        """Returns (errors, end) of the best match of the whole primer
        inside text, where end is the index just past the match. Ties go
        to the leftmost end. Returns (None, None) if text is empty."""
        m = self.length
        mask = (1 << m) - 1
        high = 1 << (m - 1)
        pv, mv, score = mask, 0, m
        best = (None, None)
        for j, base in enumerate(text):
            eq = self._peq.get(base, 0)
            xv = eq | mv
            xh = (((eq & pv) + pv) ^ pv) | eq
            ph = mv | (~(xh | pv) & mask)
            mh = pv & xh
            if ph & high:
                score += 1
            elif mh & high:
                score -= 1
            ph = (ph << 1) & mask
            mh = (mh << 1) & mask
            pv = mh | (~(xv | ph) & mask)
            mv = ph & xv
            if best[0] is None or score < best[0]:
                best = (score, j + 1)
        return best


def find_insert(seq, fwd, rev_rc, max_errors, window):
    """Locates the primers on seq. Returns (start, end, found): the region
    between the primers that were found, and how many were found. fwd and
    rev_rc may be None."""
    start, end, found = 0, len(seq), 0
    if fwd is not None:
        errors, pos = fwd.best_end(seq[:fwd.length + window])
        if errors is not None and errors <= max_errors:
            start, found = pos, found + 1
    if rev_rc is not None:
        # Search the reversed tail with the reversed primer, so the "end" of
        # that match is where the primer starts in the original read.
        tail = seq[max(start, len(seq) - rev_rc.length - window):]
        errors, pos = rev_rc.reversed.best_end(tail[::-1])
        if errors is not None and errors <= max_errors:
            end, found = len(seq) - pos, found + 1
    return start, end, found


def quality_trim(qual, cutoff):
    """Returns (start, end) after trimming low-quality bases from both ends."""
    def trim_point(scores):
        s = best = 0
        cut = len(scores)
        for i in range(len(scores) - 1, -1, -1):
            s += cutoff - scores[i]
            if s < 0:
                break
            if s > best:
                best, cut = s, i
        return cut

    scores = [ord(c) - 33 for c in qual]
    end = trim_point(scores)
    start = len(scores) - trim_point(scores[::-1])
    return (start, end) if start < end else (0, 0)


def read_fastq(path):
    with open(path, "rb") as f:
        gz = f.read(2) == b"\x1f\x8b"
    with (gzip.open(path, "rt", encoding="utf-8") if gz else open(path, encoding="utf-8")) as f:
        while True:
            header = f.readline().rstrip("\r\n")
            if not header:
                return
            seq = f.readline().rstrip("\r\n")
            f.readline()
            qual = f.readline().rstrip("\r\n")
            if not header.startswith("@") or len(seq) != len(qual):
                raise ValueError(f"{path}: malformed FASTQ record {header!r}")
            yield header, seq, qual


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--input", required=True)
    ap.add_argument("--output", required=True)
    ap.add_argument("--report", required=True)
    ap.add_argument("--forward_primer", default="")
    ap.add_argument("--reverse_primer", default="")
    ap.add_argument("--max_primer_errors", type=int, required=True)
    ap.add_argument("--primer_search_window", type=int, required=True)
    ap.add_argument("--require_both_primers", choices=["true", "false"], default="true")
    ap.add_argument("--min_quality", type=int, required=True)
    ap.add_argument("--min_length", type=int, required=True)
    ap.add_argument("--max_length", type=int, required=True)
    args = ap.parse_args()

    fwd = Primer(args.forward_primer) if args.forward_primer else None
    rev_rc = None
    if args.reverse_primer:
        rev_rc = Primer(reverse_complement(args.reverse_primer.upper()))
        rev_rc.reversed = Primer(rev_rc.seq[::-1])
    supplied = (fwd is not None) + (rev_rc is not None)
    needed = supplied if args.require_both_primers == "true" else min(supplied, 1)

    counts = dict.fromkeys(
        ["reads_in", "no_primer", "reverse_complemented", "too_short", "too_long", "reads_out"], 0)
    with open(args.output, "w", encoding="utf-8") as out:
        for header, seq, qual in read_fastq(args.input):
            counts["reads_in"] += 1
            if supplied:
                upper = seq.upper()
                region = find_insert(upper, fwd, rev_rc, args.max_primer_errors,
                                     args.primer_search_window)
                if region[2] < supplied:
                    rc_region = find_insert(reverse_complement(upper), fwd, rev_rc,
                                            args.max_primer_errors, args.primer_search_window)
                    if rc_region[2] > region[2]:
                        region = rc_region
                        seq, qual = reverse_complement(seq), qual[::-1]
                        counts["reverse_complemented"] += 1
                if region[2] < needed or region[1] < region[0]:
                    counts["no_primer"] += 1
                    continue
                seq, qual = seq[region[0]:region[1]], qual[region[0]:region[1]]
            start, end = quality_trim(qual, args.min_quality)
            seq, qual = seq[start:end], qual[start:end]
            if len(seq) < args.min_length:
                counts["too_short"] += 1
                continue
            if args.max_length and len(seq) > args.max_length:
                counts["too_long"] += 1
                continue
            counts["reads_out"] += 1
            out.write(f"{header}\n{seq}\n+\n{qual}\n")

    with open(args.report, "w", encoding="utf-8") as rep:
        for key, value in counts.items():
            rep.write(f"{key}\t{value}\n")


if __name__ == "__main__":
    main()
