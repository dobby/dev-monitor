# P1.T5 Command Context Corpus

Date: 2026-03-19
Task: P1.T5 command-line and CWD acquisition spike

## Summary

This corpus captures `argv`, raw command-line parsing, current working directory acquisition, and naming fallbacks across the fixture matrix plus visible desktop apps.

## Sampling Window

- Frames captured: `8`
- Self process included: yes
- Same-user and other-user processes: sampled when present in the live table
- Desktop apps: sampled when `NSWorkspace.runningApplications` exposed a matching live PID

## Acquisition Matrix

| Category | PID | Stable key | Expected / source | Observed name | Confidence | argv | cwd | Fallback note |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| self | `88455` | `88455-1773911463-667933` | Research generator | `swift-frontend` | inferred | present (`50` args) | present | app metadata unavailable; used first meaningful script path. |
| fixture | `88910` | `88910-1773911480-412614` | Java Jar Fixture | `dev-monitor` | weak | present (`3` args) | present | app metadata unavailable; jar path was truncated or missing. |
| fixture | `88916` | `88916-1773911480-417530` | Java Main Class Fixture | `dev-monitor` | weak | present (`4` args) | present | app metadata unavailable; generic Java command line. |
| fixture | `88671` | `88671-1773911466-399078` | Gradle Daemon Fixture | `GradleDaemon` | inferred | present (`28` args) | present | app metadata unavailable; used class segment. |
| fixture | `66978` | `66978-1773909759-204519` | Spring Boot Fixture | `marcando-api-server` | weak | present (`10` args) | present | app metadata unavailable; generic Java command line. |
| fixture | n/a | unavailable | Node Script Fixture | unavailable | unknown | missing | missing | No live process matched this fixture during the sampling window. |
| fixture | `88976` | `88976-1773911480-440581` | NPM Dev Fixture | `node` | inferred | present (`6` args) | present | app metadata unavailable; used first meaningful script path. |
| fixture | `89112` | `89112-1773911480-991202` | PNPM Workspace Fixture | `node` | inferred | present (`2` args) | present | app metadata unavailable; used first meaningful script path. |
| fixture | n/a | unavailable | Memory Hog Fixture | unavailable | unknown | missing | missing | No live process matched this fixture during the sampling window. |
| fixture | n/a | unavailable | CPU Hog Fixture | unavailable | unknown | missing | missing | No live process matched this fixture during the sampling window. |
| desktop-app | `1272` | `1272-1772816669-960738` | NSRunningApplication.localizedName | `Finder` | exact | present (`1` args) | present | No fallback needed. |
| desktop-app | `1269` | `1269-1772816669-921267` | NSRunningApplication.localizedName | `Dock` | exact | present (`1` args) | present | No fallback needed. |
| desktop-app | `81450` | `81450-1773911009-783447` | NSRunningApplication.localizedName | `Google Chrome` | exact | present (`34` args) | present | No fallback needed. |
| desktop-app | `41352` | `41352-1773908716-237073` | NSRunningApplication.localizedName | `Codex` | exact | present (`1` args) | present | No fallback needed. |
| desktop-app | `1942` | `1942-1772816741-262080` | NSRunningApplication.localizedName | `ChatGPTHelper` | exact | present (`1` args) | present | No fallback needed. |

## Highlights

- The Java fixture rows only reached weak confidence when the raw `KERN_PROCARGS2` payload was truncated or generic; the corpus records that instead of pretending the parser was exact.
- The `GradleDaemon` row was the strongest runtime-derived Java naming result in this sample.
- The `NPM Dev` and `PNPM` rows recovered the workspace folder from `cwd`, which is the intended fallback when the runtime launcher is generic.
- No live `Node Script`, `Memory Hog`, or `CPU Hog` fixture was visible in the sampling window, so those entries are explicitly marked unavailable.
- The desktop app rows came from `NSWorkspace` metadata and therefore remained exact.

## Known Gaps

- Other-user command lines and `cwd` values are often restricted or absent, so the corpus records missing data instead of fabricating a fallback.
- Raw command-line parsing from `KERN_PROCARGS2` can miss exact shell quoting, so the note stores a best-effort reconstruction rather than a byte-for-byte shell transcript.
- Desktop app coverage depends on what is actually running at sampling time, so the corpus only lists visible apps that have a live PID.
