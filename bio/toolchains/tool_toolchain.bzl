"""A generic toolchain that wraps one command-line executable."""

def _bio_tool_toolchain_impl(ctx):
    return [platform_common.ToolchainInfo(
        executable = ctx.executable.tool,
        files_to_run = ctx.attr.tool[DefaultInfo].files_to_run,
    )]

bio_tool_toolchain = rule(
    implementation = _bio_tool_toolchain_impl,
    doc = "Declares an executable as the implementation of a toolchain type.",
    attrs = {
        "tool": attr.label(
            mandatory = True,
            executable = True,
            allow_files = True,
            cfg = "exec",
            doc = "The tool binary, built from source or fetched prebuilt.",
        ),
    },
)
