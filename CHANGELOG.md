# Changelog

## 0.1.0

Initial release.

- Curated registry of 14 BloodHound Cypher attack path queries in five categories.
- Offline placeholder renderer for `{{DOMAIN}}` and `{{USER}}` with strict declared-only substitution.
- Offline validator for placeholder, string, bracket and clause keyword sanity; exits non-zero on problems.
- Registry listing with category filters and placeholder highlighting for `show`.
- Registry export as text or JSON, with stdout support via `-o -`.
- Optional query execution through an external cypher-shell binary via `run --shell`, with exit code passthrough.
- Test runner in `tests/runtests.lua` covering registry completeness, validation, rendering, JSON export and CLI dispatch.
