"""Test-only rule: records tool versions resolved through the toolchains."""

MINIMAP2 = "//bio/toolchains:minimap2_toolchain_type"
SEQKIT = "//bio/toolchains:seqkit_toolchain_type"

def _tool_versions_impl(ctx):
    minimap2 = ctx.toolchains[MINIMAP2]
    seqkit = ctx.toolchains[SEQKIT]
    out = ctx.actions.declare_file(ctx.label.name + ".txt")
    ctx.actions.run_shell(
        outputs = [out],
        tools = [minimap2.files_to_run, seqkit.files_to_run],
        arguments = [minimap2.executable.path, seqkit.executable.path, out.path],
        command = """
set -euo pipefail
printf 'minimap2\\t%s\\n' "$("$1" --version)" > "$3"
printf 'seqkit\\t%s\\n' "$("$2" version)" >> "$3"
""",
        mnemonic = "ToolVersions",
        # Clear PATH so the tools can only come from the toolchains.
        env = {"PATH": "/usr/bin:/bin"},
    )
    return [DefaultInfo(files = depset([out]))]

tool_versions = rule(
    implementation = _tool_versions_impl,
    toolchains = [MINIMAP2, SEQKIT],
)
