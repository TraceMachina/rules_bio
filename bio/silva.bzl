"""Repository rule for fetching a pinned SILVA release. Use with `use_repo_rule`."""

load("//bio/private:silva.bzl", _silva_db = "silva_db")

silva_db = _silva_db
