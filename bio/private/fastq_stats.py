import gzip
import sys

def _open(path):
    with open(path, "rb") as f:
        magic = f.read(2)
    if magic == b"\x1f\x8b":
        return gzip.open(path, "rt", encoding="utf-8")
    return open(path, encoding="utf-8")

def main(fastq_path, out_path):
    reads = bases = qual_sum = gc = 0
    with _open(fastq_path) as f:
        while True:
            header = f.readline()
            if not header:
                break
            seq = f.readline().strip()
            f.readline()  # '+' line
            qual = f.readline().strip()
            reads += 1
            bases += len(seq)
            gc += seq.upper().count("G") + seq.upper().count("C")
            qual_sum += sum(ord(c) - 33 for c in qual)  # Phred+33
    with open(out_path, "w", encoding="utf-8") as out:
        out.write(f"reads\t{reads}\n")
        out.write(f"bases\t{bases}\n")
        out.write(f"mean_quality\t{qual_sum / bases if bases else 0:.2f}\n")
        out.write(f"gc_percent\t{100 * gc / bases if bases else 0:.2f}\n")

if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
