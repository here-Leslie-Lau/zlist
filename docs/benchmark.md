# Benchmarks

Full breakdown behind the summary tables in [README.md](../README.md#benchmark).

## Setup

- **Machine**: Apple M4, macOS
- **Tools**: `hyperfine 2.0.0`, `zl` (`zig build -Doptimize=ReleaseFast`, Zig `0.18.0-dev`), `eza v0.23.5 [+git]`, `lsd 1.2.0`
- **Runs**: `--warmup 3`, default run count on smaller dirs and 5 runs on the heavy 10k/50k cases

### Keeping it fair

- **Colors & icons**: `hyperfine` pipes stdout to `/dev/null`, so all three tools explicitly force color and icons (`zl --color always`, `eza --icons always --color always`, `lsd --icon always --color always`).
- **Grid quirk**: `lsd` has no `--grid` flag and drops to one-per-line when piped. That actually lets `lsd` skip multi-column layout work while `zl` and `eza --grid` still compute an 80-column grid.
- **Long columns**: `zl -l` and `lsd -l` show the group column by default, while `eza -l` hides it unless you pass `-g`. Every long-view run passes `-g` to `eza` so all three print the same columns.
- **Tree vs recursive**: `zl -R` renders a tree, so it's paired with `eza -T` and `lsd --tree`.

### Datasets

- **Flat dirs** (`50`, `500`, `5,000`, `50,000`): throwaway folders with `n` 120-byte text files (`file_0.txt` …).
- **Nested trees**:
  - `1k`: 10 dirs × 10 subdirs × 10 files (1,000 files, 110 dirs)
  - `5k`: 20 dirs × 10 subdirs × 25 files (5,000 files, 220 dirs)
  - `10k`: 20 dirs × 10 subdirs × 5 sub-subdirs × 10 files (10,000 files, 1,220 dirs)
- **Git repos**:
  - `500`: 50 root files + 10 subdirs × 45 files, plus 15 modified, 15 untracked, and 60 gitignored files
  - `5,000`: 200 root files + 20 subdirs × 240 files, plus 15 modified, 15 untracked, and 60 gitignored files

All times below are wall clock `mean ± σ`, with `[U / S]` (user / system CPU time) and average peak RSS (`MiB`).

---

## Grid

```bash
zl --color always <dir>
eza --icons always --color always --grid <dir>
lsd --icon always --color always <dir>
```

| Tool | n=50 | n=500 | n=5,000 | n=50,000 | Peak RSS (50k) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `zl` | `1.4 ms ± 0.2 ms` [U 0.6 / S 0.4] | `1.6 ms ± 0.1 ms` [U 0.6 / S 0.5] | `4.0 ms ± 0.1 ms` [U 1.6 / S 1.9] | `32.2 ms ± 0.5 ms` [U 14.5 / S 17.0] | `24.6 MiB` |
| `eza` | `5.1 ms ± 0.2 ms` [U 3.3 / S 1.1] | `6.7 ms ± 0.2 ms` [U 4.0 / S 2.0] | `27.4 ms ± 0.7 ms` [U 12.2 / S 14.3] | `245.3 ms ± 1.9 ms` [U 112.1 / S 131.5] | `90.8 MiB` |
| `lsd` | `4.1 ms ± 0.2 ms` [U 1.6 / S 1.9] | `16.5 ms ± 0.5 ms` [U 2.9 / S 12.9] | `148.6 ms ± 1.8 ms` [U 15.6 / S 132.0] | `1.655 s ± 0.007 s` [U 143.6 ms / S 1.510 s] | `37.0 MiB` |

`zl` stays around 3.6–7.6× faster than `eza`. `lsd` `stat`s everything even in plain mode, so it chugs once a folder hits a few thousand entries (over 50× slower at 50k).

---

## Long View (`-l`)

```bash
zl -l --color always <dir>
eza -lg --icons always --color always <dir>
lsd -l --icon always --color always <dir>
```

| Tool | n=500 | n=5,000 | n=50,000 | Peak RSS (50k) |
| :--- | :--- | :--- | :--- | :--- |
| `zl` | `3.7 ms ± 0.2 ms` [U 0.8 / S 1.5] | `17.1 ms ± 0.4 ms` [U 2.4 / S 13.0] | `154.4 ms ± 1.5 ms` [U 20.3 / S 132.0] | `24.8 MiB` |
| `eza` | `15.1 ms ± 0.3 ms` [U 7.7 / S 60.4] | `89.3 ms ± 0.8 ms` [U 41.2 / S 564.8] | `833.3 ms ± 3.7 ms` [U 377.9 ms / S 5.428 s] | `220.7 MiB` |
| `lsd` | `21.5 ms ± 0.5 ms` [U 5.6 / S 13.9] | `170.0 ms ± 2.3 ms` [U 34.2 / S 133.4] | `1.846 s ± 0.051 s` [U 329.8 ms / S 1.513 s] | `89.0 MiB` |

Even without multi-threaded `stat` yet, `zl` comes in ~5.4× faster than `eza` and ~12× faster than `lsd` at 50k files, while using ~9× less memory than `eza` (`24.8 MiB` vs `220.7 MiB`).

---

## Tree View (`-R`)

```bash
zl -R --color always <tree>
eza -T --icons always --color always <tree>
lsd --tree --icon always --color always <tree>
```

| Tool | 1k files | 5k files | 10k files | Peak RSS (10k) |
| :--- | :--- | :--- | :--- | :--- |
| `zl` | `3.2 ms ± 0.5 ms` [U 0.8 / S 2.0] | `6.5 ms ± 1.3 ms` [U 1.2 / S 4.6] | `21.6 ms ± 0.4 ms` [U 2.3 / S 18.6] | `1.9 MiB` |
| `eza` | `17.3 ms ± 1.1 ms` [U 9.5 / S 38.4] | `46.7 ms ± 3.7 ms` [U 23.9 / S 114.4] | `134.7 ms ± 2.7 ms` [U 58.1 / S 391.0] | `11.7 MiB` |
| `lsd` | `41.7 ms ± 4.1 ms` [U 5.4 / S 34.7] | `164.9 ms ± 8.8 ms` [U 14.6 / S 148.4] | `388.1 ms ± 18.5 ms` [U 29.9 / S 354.2] | `17.4 MiB` |

`zl` streams the tree as it walks instead of buffering the whole thing up front, so memory sits flat at `1.9 MiB` whether there are 1k or 10k files.

---

## Recursive Long View (`-l -R`)

```bash
zl -l -R --color always <tree>
eza -lTg --icons always --color always <tree>
lsd -l --tree --icon always --color always <tree>
```

| Tool | 1k files | 5k files | 10k files | Peak RSS (10k) |
| :--- | :--- | :--- | :--- | :--- |
| `zl` | `7.2 ms ± 0.9 ms` [U 1.2 / S 4.6] | `19.0 ms ± 0.6 ms` [U 2.3 / S 15.1] | `49.4 ms ± 0.4 ms` [U 4.6 / S 43.0] | `5.9 MiB` |
| `eza` | `34.9 ms ± 2.3 ms` [U 16.0 / S 102.6] | `115.2 ms ± 5.1 ms` [U 51.8 / S 459.0] | `295.5 ms ± 21.3 ms` [U 106.7 ms / S 877.2 ms] | `35.5 MiB` |
| `lsd` | `45.3 ms ± 2.3 ms` [U 9.9 / S 33.1] | `194.1 ms ± 9.9 ms` [U 35.3 / S 154.9] | `425.3 ms ± 11.7 ms` [U 69.1 / S 353.6] | `32.0 MiB` |

Pretty steady ~6× over `eza` and ~8.6× over `lsd` at 10k files, at a fraction of the RAM (`5.9 MiB` vs `35.5 MiB` / `32.0 MiB`).

---

## Recursive Dir Sizes (`-l --du`)

```bash
zl -l --du --color always <tree>
eza -lg --total-size --icons always --color always <tree>
lsd -l --total-size --icon always --color always <tree>
```

| Tool | 1k files | 5k files | 10k files | Peak RSS (10k) |
| :--- | :--- | :--- | :--- | :--- |
| `zl` | `6.3 ms ± 0.2 ms` [U 0.8 / S 4.1] | `17.3 ms ± 0.5 ms` [U 1.2 / S 14.5] | `46.0 ms ± 0.3 ms` [U 2.1 / S 42.2] | `1.9 MiB` |
| `eza` | `11.5 ms ± 0.4 ms` [U 4.5 / S 6.8] | `25.7 ms ± 0.6 ms` [U 6.8 / S 19.7] | `57.9 ms ± 0.6 ms` [U 10.3 / S 48.2] | `6.5 MiB` |
| `lsd` | `10.1 ms ± 0.4 ms` [U 2.7 / S 5.5] | `23.6 ms ± 0.7 ms` [U 4.2 / S 17.2] | `54.1 ms ± 0.3 ms` [U 6.5 / S 45.4] | `6.9 MiB` |

The closest race in the bunch. At 10k files, `zl` spends `42.2 ms` out of `46.0 ms` in the kernel just walking dirs and running `stat`, so there's not much userspace overhead left to shave. Still edges both out (~18–26% faster) at `1.9 MiB` RSS.

---

## Long View + Git (`-l -g`)

```bash
zl -l -g --color always <repo>
eza -lg --git --icons always --color always <repo>
lsd -l -g --icon always --color always <repo>
```

| Tool | 500-file repo | 5,000-file repo | Peak RSS (5k) |
| :--- | :--- | :--- | :--- |
| `zl` | `12.9 ms ± 0.4 ms` [U 4.5 / S 5.0] | `18.1 ms ± 1.0 ms` [U 6.0 / S 31.3] | `7.0 MiB` |
| `eza` | `19.1 ms ± 0.4 ms` [U 10.6 / S 10.7] | `40.1 ms ± 0.5 ms` [U 16.6 / S 30.4] | `14.3 MiB` |
| `lsd` | `12.4 ms ± 0.3 ms` [U 4.0 / S 6.5] | `33.7 ms ± 0.7 ms` [U 9.7 / S 22.1] | `9.2 MiB` |

Neck and neck with `lsd` on a tiny repo (basically process startup + `git` overhead), then pulls ~1.9× ahead of `lsd` and ~2.2× ahead of `eza` once the repo grows to 5k tracked files.
