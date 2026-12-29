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
| `zl` | `1.4 ms ± 0.2 ms` [U 0.6 / S 0.4] | `1.5 ms ± 0.0 ms` [U 0.6 / S 0.5] | `4.1 ms ± 0.7 ms` [U 1.6 / S 2.0] | `30.5 ms ± 0.5 ms` [U 13.7 / S 16.4] | `10.1 MiB` |
| `eza` | `4.8 ms ± 0.1 ms` [U 3.1 / S 1.0] | `6.5 ms ± 0.2 ms` [U 3.9 / S 2.0] | `27.1 ms ± 0.3 ms` [U 12.1 / S 14.1] | `244.6 ms ± 3.0 ms` [U 111.3 / S 131.7] | `90.8 MiB` |
| `lsd` | `4.0 ms ± 0.3 ms` [U 1.5 / S 1.8] | `16.5 ms ± 0.8 ms` [U 3.0 / S 12.8] | `148.3 ms ± 1.2 ms` [U 15.4 / S 132.0] | `1.685 s ± 0.014 s` [U 147.4 ms / S 1.531 s] | `36.9 MiB` |

`zl` stays around 3.6–8× faster than `eza` while using ~9× less RAM at 50k (`10.1 MiB` vs `90.8 MiB`). `lsd` `stat`s everything even in plain mode, so it chugs once a folder hits a few thousand entries (over 55× slower at 50k).

---

## Long View (`-l`)

```bash
zl -l --color always <dir>
eza -lg --icons always --color always <dir>
lsd -l --icon always --color always <dir>
```

| Tool | n=500 | n=5,000 | n=50,000 | Peak RSS (50k) |
| :--- | :--- | :--- | :--- | :--- |
| `zl` | `3.7 ms ± 0.2 ms` [U 0.8 / S 1.5] | `16.0 ms ± 0.5 ms` [U 2.3 / S 12.0] | `152.0 ms ± 0.7 ms` [U 19.4 / S 130.6] | `10.3 MiB` |
| `eza` | `15.1 ms ± 0.3 ms` [U 7.7 / S 60.1] | `89.2 ms ± 0.7 ms` [U 41.2 / S 568.7] | `835.2 ms ± 3.3 ms` [U 377.3 ms / S 5.394 s] | `220.6 MiB` |
| `lsd` | `21.3 ms ± 0.5 ms` [U 5.5 / S 13.7] | `169.9 ms ± 1.7 ms` [U 34.2 / S 133.4] | `1.869 s ± 0.039 s` [U 316.4 ms / S 1.545 s] | `89.0 MiB` |

Even without multi-threaded `stat` yet, `zl` comes in ~5.5× faster than `eza` and ~12× faster than `lsd` at 50k files, while using ~21× less memory than `eza` (`10.3 MiB` vs `220.6 MiB`).

---

## Tree View (`-R`)

```bash
zl -R --color always <tree>
eza -T --icons always --color always <tree>
lsd --tree --icon always --color always <tree>
```

| Tool | 1k files | 5k files | 10k files | Peak RSS (10k) |
| :--- | :--- | :--- | :--- | :--- |
| `zl` | `3.0 ms ± 0.1 ms` [U 0.7 / S 1.9] | `5.8 ms ± 0.4 ms` [U 1.1 / S 4.3] | `19.8 ms ± 0.8 ms` [U 2.1 / S 17.3] | `1.9 MiB` |
| `eza` | `17.0 ms ± 0.5 ms` [U 9.1 / S 36.6] | `45.6 ms ± 0.5 ms` [U 23.7 / S 117.0] | `133.7 ms ± 2.1 ms` [U 57.1 / S 368.9] | `11.7 MiB` |
| `lsd` | `36.2 ms ± 2.4 ms` [U 4.4 / S 31.0] | `160.5 ms ± 1.1 ms` [U 13.9 / S 145.7] | `373.1 ms ± 2.0 ms` [U 28.1 / S 343.9] | `17.4 MiB` |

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
| `zl` | `6.6 ms ± 0.3 ms` [U 1.0 / S 4.1] | `19.5 ms ± 0.5 ms` [U 2.2 / S 15.6] | `51.1 ms ± 0.5 ms` [U 4.9 / S 44.3] | `5.0 MiB` |
| `eza` | `33.7 ms ± 0.7 ms` [U 15.6 / S 104.1] | `108.6 ms ± 3.8 ms` [U 48.8 / S 446.9] | `282.8 ms ± 9.3 ms` [U 113.5 ms / S 975.4 ms] | `35.5 MiB` |
| `lsd` | `43.9 ms ± 0.7 ms` [U 9.5 / S 32.2] | `184.7 ms ± 1.2 ms` [U 33.3 / S 149.1] | `420.1 ms ± 1.4 ms` [U 69.8 / S 347.8] | `32.0 MiB` |

Pretty steady ~5.5× over `eza` and ~8.2× over `lsd` at 10k files, at a fraction of the RAM (`5.0 MiB` vs `35.5 MiB` / `32.0 MiB`).

---

## Recursive Dir Sizes (`-l --du`)

```bash
zl -l --du --color always <tree>
eza -lg --total-size --icons always --color always <tree>
lsd -l --total-size --icon always --color always <tree>
```

| Tool | 1k files | 5k files | 10k files | Peak RSS (10k) |
| :--- | :--- | :--- | :--- | :--- |
| `zl` | `6.3 ms ± 0.3 ms` [U 0.8 / S 4.1] | `18.3 ms ± 0.5 ms` [U 1.3 / S 15.4] | `48.0 ms ± 0.8 ms` [U 2.2 / S 44.0] | `1.9 MiB` |
| `eza` | `11.6 ms ± 0.4 ms` [U 4.6 / S 7.0] | `26.5 ms ± 0.4 ms` [U 6.7 / S 20.4] | `59.9 ms ± 0.7 ms` [U 10.4 / S 49.9] | `6.4 MiB` |
| `lsd` | `10.2 ms ± 0.4 ms` [U 2.7 / S 5.6] | `24.1 ms ± 0.6 ms` [U 4.2 / S 17.9] | `55.9 ms ± 0.5 ms` [U 6.4 / S 47.3] | `6.9 MiB` |

The closest race in the bunch. At 10k files, `zl` spends `44.0 ms` out of `48.0 ms` in the kernel just walking dirs and running `stat`, so there's not much userspace overhead left to shave. Still edges both out (~17–25% faster) at `1.9 MiB` RSS.

---

## Long View + Git (`-l -g`)

```bash
zl -l -g --color always <repo>
eza -lg --git --icons always --color always <repo>
lsd -l -g --icon always --color always <repo>
```

| Tool | 500-file repo | 5,000-file repo | Peak RSS (5k) |
| :--- | :--- | :--- | :--- |
| `zl` | `12.8 ms ± 1.0 ms` [U 4.4 / S 5.0] | `18.9 ms ± 1.4 ms` [U 6.3 / S 31.7] | `7.0 MiB` |
| `eza` | `19.2 ms ± 0.4 ms` [U 10.6 / S 10.8] | `44.8 ms ± 4.5 ms` [U 17.2 / S 34.5] | `14.3 MiB` |
| `lsd` | `12.6 ms ± 0.5 ms` [U 4.0 / S 6.6] | `36.4 ms ± 2.5 ms` [U 10.0 / S 24.2] | `9.2 MiB` |

Neck and neck with `lsd` on a tiny repo (basically process startup + `git` overhead), then pulls ~1.9× ahead of `lsd` and ~2.4× ahead of `eza` once the repo grows to 5k tracked files.
