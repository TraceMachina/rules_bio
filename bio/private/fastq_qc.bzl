load(":fastq_files.bzl", "FASTQ_EXTENSIONS")
load(":providers.bzl", "FastqInfo")

def _fastq_qc_impl(ctx):
    report = ctx.actions.declare_file(ctx.label.name + "_qc.txt")
    ctx.actions.run(
        inputs = [ctx.file.fastq],
        outputs = [report],
        executable = ctx.executable._tool,
        arguments = [ctx.file.fastq.path, report.path],
        mnemonic = "FastqQC",
        progress_message = "Running QC on %s" % ctx.file.fastq.short_path,
    )
    return [
        DefaultInfo(files = depset([report])),
        FastqInfo(
            reads = ctx.file.fastq,
            sample = ctx.attr.sample or ctx.label.name,
            platform = ctx.attr.platform,
        ),
    ]

fastq_qc = rule(
    implementation = _fastq_qc_impl,
    attrs = {
        "fastq": attr.label(allow_single_file = FASTQ_EXTENSIONS, mandatory = True),
        "sample": attr.string(doc = "Sample name; defaults to the target name."),
        "platform": attr.string(
            default = "illumina",
            values = ["illumina", "nanopore"],
        ),
        "_tool": attr.label(
            default = "//bio/private:fastq_stats",
            executable = True,
            cfg = "exec",
        ),
    },
)
