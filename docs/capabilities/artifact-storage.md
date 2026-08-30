# Artifact storage

flex publishes a prepared directory as an immutable Artifact in an explicit local Artifact store. The Artifact's path combines its Git SHA-256 tree identity with the caller-provided package name and resolved version.

## Behaviors
- Creates or repairs the Artifact store root with owner-only access.
- Represents regular-file bytes, executable state, raw names, directories including empty directories, and symlink target text in the Artifact identity.
- Includes hidden files and VCS metadata without following absolute, escaping, or dangling symlinks.
- Copies hard-linked paths independently and leaves the prepared source unchanged.
- Rejects invalid source roots, package names, resolved versions, and unsupported filesystem entries without publishing partial Artifacts.
- Publishes complete Artifacts with one atomic rename, leaving each Artifact root owner-only (`0700`) and its contents read-only (`0555` directories and executable files, `0444` other files).
- Returns the same verified Artifact for repeated or concurrent requests with identical content, name, and version.
- Gives identical content the same tree identity while keeping different name or version suffixes at distinct paths.
- Repairs permission drift to that profile when existing content still matches its identity.
- Reports existing content corruption without replacing it.

## Out of scope
- Fetching, downloading, archive extraction, or wrapping bare files.
- Receipts, Generations, rollback, activation, and garbage collection.
- Deduplication across different package names or versions.
- Preserving ownership, timestamps, ACLs, xattrs, sparse allocation, or hard-link relationships.
