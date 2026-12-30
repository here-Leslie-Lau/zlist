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
| `zl` | `1.4 ms ± 0.4 ms` [U 0.6 / S 0.4] | `1.5 ms ± 0.1 ms` [U 0.6 / S 0.5] | `4.1 ms ± 0.3 ms` [U 1.6 / S 2.0] | `30.4 ms ± 0.1 ms` [U 13.2 / S 16.4] | `3.9 MiB` |
| `eza` | `6.4 ms ± 1.6 ms` [U 3.9 / S 1.6] | `7.1 ms ± 0.8 ms` [U 4.1 / S 2.3] | `27.8 ms ± 1.3 ms` [U 12.3 / S 14.5] | `250.1 ms ± 3.7 ms` [U 112.9 / S 135.3] | `90.8 MiB` |
| `lsd` | `4.4 ms ± 0.6 ms` [U 1.7 / S 2.0] | `17.8 ms ± 1.5 ms` [U 3.3 / S 13.6] | `148.7 ms ± 1.9 ms` [U 15.7 / S 132.0] | `1.685 s ± 0.026 s` [U 147.3 ms / S 1.532 s] | `36.9 MiB` |

`zl` stays around 4.5–8.2× faster than `eza` while using ~23× less RAM at 50k (`3.9 MiB` vs `90.8 MiB`). `lsd` `stat`s everything even in plain mode, so it chugs once a folder hits a few thousand entries (over 55× slower at 50k).

---

## Long View (`-l`)

```bash
zl -l --color always <dir>
eza -lg --icons always --color always <dir>
lsd -l --icon always --color always <dir>
```

| Tool | n=500 | n=5,000 | n=50,000 | Peak RSS (50k) |
| :--- | :--- | :--- | :--- | :--- |
| `zl` | `3.7 ms ± 0.2 ms` [U 0.8 / S 1.5] | `16.4 ms ± 0.4 ms` [U 2.3 / S 12.3] | `150.3 ms ± 0.9 ms` [U 19.2 / S 129.1] | `9.8 MiB` |
| `eza` | `15.1 ms ± 0.4 ms` [U 7.6 / S 61.7] | `90.0 ms ± 0.8 ms` [U 41.0 / S 586.7] | `843.1 ms ± 2.6 ms` [U 382.3 ms / S 5.592 s] | `220.6 MiB` |
| `lsd` | `21.4 ms ± 0.7 ms` [U 5.6 / S 13.8] | `173.2 ms ± 3.2 ms` [U 35.2 / S 135.6] | `1.851 s ± 0.023 s` [U 317.8 ms / S 1.530 s] | `89.1 MiB` |

Even without multi-threaded `stat` yet, `zl` comes in ~5.6× faster than `eza` and ~12× faster than `lsd` at 50k files, while using ~22.5× less memory than `eza` (`9.8 MiB` vs `220.6 MiB`).

---

## Tree View (`-R`)

```bash
zl -R --color always <tree>
eza -T --icons always --color always <tree>
lsd --tree --icon always --color always <tree>
```

| Tool | 1k files | 5k files | 10k files | Peak RSS (10k) |
| :--- | :--- | :--- | :--- | :--- |
| `zl` | `3.0 ms ± 0.2 ms` [U 0.7 / S 1.9] | `5.7 ms ± 0.3 ms` [U 1.1 / S 4.2] | `19.8 ms ± 0.3 ms` [U 2.0 / S 17.3] | `1.9 MiB` |
| `eza` | `16.8 ms ± 0.4 ms` [U 9.0 / S 36.9] | `45.6 ms ± 0.6 ms` [U 23.3 / S 116.5] | `134.7 ms ± 0.6 ms` [U 58.6 / S 373.0] | `11.7 MiB` |
| `lsd` | `36.3 ms ± 0.7 ms` [U 4.4 / S 31.1] | `160.7 ms ± 2.4 ms` [U 13.9 / S 145.9] | `369.2 ms ± 5.1 ms` [U 27.8 / S 340.4] | `17.4 MiB` |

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
| `zl` | `6.7 ms ± 0.3 ms` [U 1.0 / S 4.2] | `20.0 ms ± 0.4 ms` [U 2.2 / S 16.0] | `50.0 ms ± 1.7 ms` [U 4.5 / S 43.6] | `5.0 MiB` |
| `eza` | `33.7 ms ± 0.7 ms` [U 15.6 / S 105.5] | `110.2 ms ± 3.4 ms` [U 49.9 / S 462.3] | `283.0 ms ± 3.9 ms` [U 111.1 ms / S 953.5 ms] | `35.5 MiB` |
| `lsd` | `43.7 ms ± 0.8 ms` [U 9.5 / S 32.0] | `183.9 ms ± 2.6 ms` [U 33.2 / S 148.3] | `425.1 ms ± 16.0 ms` [U 68.9 / S 353.6] | `32.1 MiB` |

Pretty steady ~5.7× over `eza` and ~8.5× over `lsd` at 10k files, at a fraction of the RAM (`5.0 MiB` vs `35.5 MiB` / `32.1 MiB`).

---

## Recursive Dir Sizes (`-l --du`)

```bash
zl -l --du --color always <tree>
eza -lg --total-size --icons always --color always <tree>
lsd -l --total-size --icon always --color always <tree>
```

| Tool | 1k files | 5k files | 10k files | Peak RSS (10k) |
| :--- | :--- | :--- | :--- | :--- |
| `zl` | `6.3 ms ± 0.3 ms` [U 0.8 / S 4.1] | `18.5 ms ± 0.8 ms` [U 1.2 / S 15.5] | `52.9 ms ± 2.1 ms` [U 2.3 / S 48.2] | `1.9 MiB` |
| `eza` | `11.6 ms ± 0.3 ms` [U 4.5 / S 6.9] | `26.6 ms ± 0.5 ms` [U 6.7 / S 20.5] | `61.4 ms ± 0.9 ms` [U 10.6 / S 51.3] | `6.4 MiB` |
| `lsd` | `10.3 ms ± 0.3 ms` [U 2.7 / S 5.6] | `25.5 ms ± 1.8 ms` [U 4.4 / S 18.8] | `58.2 ms ± 3.4 ms` [U 6.8 / S 48.9] | `6.9 MiB` |

The closest race in the bunch. At 10k files, `zl` spends `48.2 ms` out of `52.9 ms` in the kernel just walking dirs and running `stat`, so there's not much userspace overhead left to shave. Still edges both out (~10–16% faster) at `1.9 MiB` RSS.

---

## Long View + Git (`-l -g`)

```bash
zl -l -g --color always <repo>
eza -lg --git --icons always --color always <repo>
lsd -l -g --icon always --color always <repo>
```

| Tool | 500-file repo | 5,000-file repo | Peak RSS (5k) |
| :--- | :--- | :--- | :--- |
| `zl` | `14.7 ms ± 1.9 ms` [U 5.2 / S 6.0] | `19.0 ms ± 2.2 ms` [U 6.5 / S 32.8] | `7.0 MiB` |
| `eza` | `19.5 ms ± 1.4 ms` [U 10.8 / S 11.4] | `43.2 ms ± 1.6 ms` [U 17.2 / S 32.9] | `14.3 MiB` |
| `lsd` | `11.4 ms ± 0.2 ms` [U 3.8 / S 6.0] | `35.4 ms ± 3.5 ms` [U 9.9 / S 23.4] | `9.2 MiB` |

Slightly behind `lsd` on a tiny repo (mostly process startup + `git` overhead), then pulls ~1.9× ahead of `lsd` and ~2.3× ahead of `eza` once the repo grows to 5k tracked files.
