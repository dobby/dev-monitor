# P1.T3 Metrics Sample

Date: 2026-03-19
Task: P1.T3 memory, disk, and energy metrics

## Summary

The Phase 1 bridge now maps `rusage_info_current` into `footprintBytes`, `diskReadBytes`, `diskWriteBytes`, and `energyNanojoules`, with `PROC_PIDTASKINFO` filling `residentBytes`, `virtualBytes`, and `threadCount` when available.

`footprintBytes` remains the primary memory number for sorting and review.

## Live Sample

Source:
- `docs/implementation/artifacts/p1-t6-snapshot-export.json`

Top live rows by footprint from the integrated app export:

| Stable key | Display name | Footprint bytes | Resident bytes | Disk read bytes | Disk write bytes | Energy nJ |
| --- | --- | --- | --- | --- | --- | --- |
| `83169-1773911153288236` | `IntelliJ IDEA-EAP` | `3597750208` | `317210624` | `5350461440` | `209874944` | `679426790707` |
| `66978-1773909759204519` | `java` | `1695570432` | `468615168` | `1963479040` | `135168` | `88596151269` |
| `65814-1773909714906619` | `java` | `1437488576` | `8863744` | `738140160` | `16625664` | `174886496742` |
| `65618-1773909706987006` | `java` | `1133778816` | `26116096` | `566288384` | `16584704` | `82887133872` |
| `66696-1773909746011865` | `java` | `1100059712` | `8880128` | `462708736` | `5500928` | `75796612534` |

## Validation Notes

- The bridge tests confirm unavailable metrics remain `nil` instead of being coerced to zero.
- The live export shows non-zero footprint, I/O, and energy values on active same-user processes.
- `residentBytes` and `virtualBytes` are present when `PROC_PIDTASKINFO` succeeds, but the primary review metric remains `footprintBytes`.
