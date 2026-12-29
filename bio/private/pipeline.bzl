"""microbiome_16s_pipeline: the whole 16S workflow from one call."""

def _impl(name, visibility, **kwargs):
    pass

microbiome_16s_pipeline = macro(
    implementation = _impl,
    attrs = {
        "samples": attr.label_list(mandatory = True, configurable = False),
        "db": attr.label(mandatory = True, configurable = False),
        "platform": attr.string(mandatory = True, configurable = False),
        "forward_primer": attr.string(configurable = False),
        "reverse_primer": attr.string(configurable = False),
    },
)
