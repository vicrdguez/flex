# Tasks — Add local Artifact storage

## Behavioral
- [ ] B1  Publish a Git-compatible immutable Artifact      → behavior.md §1
- [ ] B2  Include empty directories in identity            → behavior.md §2
- [ ] B3  Reject invalid Store inputs                      → behavior.md §3
- [ ] B4  Reject unsupported entries without residue       → behavior.md §4
- [ ] B5  Repeat a completed put                           → behavior.md §5
- [ ] B6  Race concurrent puts                             → behavior.md §6
- [ ] B7  Keep readable paths distinct from identity       → behavior.md §7
- [ ] B8  Repair permission drift to the pinned profile    → behavior.md §8
- [ ] B9  Refuse corrupted existing content                → behavior.md §9

## Chores
- [ ] C1  Remove generated placeholder behavior and the empty supervisor; configure OTP `:crypto`

## Docs
- [ ] D1  Update `docs/capabilities/artifact-storage.md` to the pinned permission contract
