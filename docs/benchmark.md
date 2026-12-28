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
| `zl` | `1.2 ms ± 0.0 ms` [U 0.5 / S 0.4] | `1.5 ms ± 0.0 ms` [U 0.6 / S 0.5] | `4.0 ms ± 0.1 ms` [U 1.6 / S 1.9] | `31.9 ms ± 0.3 ms` [U 14.5 / S 16.7] | `26.5 MiB` |
| `eza` | `4.9 ms ± 0.1 ms` [U 3.2 / S 1.0] | `6.7 ms ± 0.2 ms` [U 4.0 / S 2.0] | `27.3 ms ± 0.6 ms` [U 12.2 / S 14.2] | `243.5 ms ± 1.1 ms` [U 110.9 / S 131.0] | `90.8 MiB` |
| `lsd` | `4.1 ms ± 0.1 ms` [U 1.6 / S 1.9] | `16.5 ms ± 0.5 ms` [U 2.9 / S 12.9] | `147.5 ms ± 1.7 ms` [U 15.4 / S 131.1] | `1.653 s ± 0.002 s` [U 143.2 ms / S 1.508 s] | `37.0 MiB` |

`zl` stays around 4–7.6× faster than `eza`. `lsd` `stat`s everything even in plain mode, so it chugs once a folder hits a few thousand entries (over 50× slower at 50k).

---

## Long View (`-l`)

```bash
zl -l --color always <dir>
eza -lg --icons always --color always <dir>
lsd -l --icon always --color always <dir>
```

| Tool | n=500 | n=5,000 | n=50,000 | Peak RSS (50k) |
| :--- | :--- | :--- | :--- | :--- |
| `zl` | `3.6 ms ± 0.2 ms` [U 0.8 / S 1.5] | `16.9 ms ± 0.4 ms` [U 2.4 / S 12.7] | `152.1 ms ± 0.8 ms` [U 20.1 / S 130.0] | `26.7 MiB` |
| `eza` | `15.1 ms ± 0.2 ms` [U 7.6 / S 61.5] | `89.9 ms ± 0.6 ms` [U 41.1 / S 586.5] | `837.8 ms ± 4.3 ms` [U 384.0 ms / S 5.589 s] | `220.6 MiB` |
| `lsd` | `21.4 ms ± 0.6 ms` [U 5.6 / S 13.7] | `169.1 ms ± 2.7 ms` [U 34.4 / S 132.4] | `1.817 s ± 0.046 s` [U 321.1 ms / S 1.492 s] | `89.0 MiB` |

Even without multi-threaded `stat` yet, `zl` comes in ~5.5× faster than `eza` and ~12× faster than `lsd` at 50k files, while using ~8× less memory than `eza` (`26.7 MiB` vs `220.6 MiB`).

---

## Tree View (`-R`)

```bash
zl -R --color always <tree>
eza -T --icons always --color always <tree>
lsd --tree --icon always --color always <tree>
```

| Tool | 1k files | 5k files | 10k files | Peak RSS (10k) |
| :--- | :--- | :--- | :--- | :--- |
| `zl` | `3.0 ms ± 0.2 ms` [U 0.7 / S 1.9] | `5.6 ms ± 0.2 ms` [U 1.1 / S 4.1] | `19.9 ms ± 0.8 ms` [U 2.1 / S 17.3] | `1.9 MiB` |
| `eza` | `16.8 ms ± 0.5 ms` [U 9.2 / S 38.2] | `45.2 ms ± 0.7 ms` [U 23.8 / S 118.6] | `133.0 ms ± 1.3 ms` [U 56.7 / S 364.4] | `11.7 MiB` |
| `lsd` | `35.9 ms ± 0.9 ms` [U 4.4 / S 30.7] | `159.1 ms ± 1.8 ms` [U 13.7 / S 144.5] | `368.3 ms ± 2.1 ms` [U 28.0 / S 339.4] | `17.4 MiB` |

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
| `zl` | `6.7 ms ± 0.3 ms` [U 1.0 / S 4.1] | `19.4 ms ± 0.6 ms` [U 2.3 / S 15.5] | `49.8 ms ± 0.3 ms` [U 4.6 / S 43.4] | `5.9 MiB` |
| `eza` | `33.5 ms ± 1.0 ms` [U 15.7 / S 106.7] | `109.8 ms ± 5.5 ms` [U 50.1 / S 478.5] | `288.2 ms ± 15.7 ms` [U 121.7 ms / S 1.074 s] | `35.5 MiB` |
| `lsd` | `43.3 ms ± 0.9 ms` [U 9.5 / S 31.7] | `182.2 ms ± 2.0 ms` [U 33.4 / S 146.4] | `390.2 ms ± 1.3 ms` [U 69.0 / S 318.8] | `32.1 MiB` |

Pretty steady ~5.8× over `eza` and ~7.8× over `lsd` at 10k files, at a fraction of the RAM (`5.9 MiB` vs `35.5 MiB` / `32.1 MiB`).

---

## Recursive Dir Sizes (`-l --du`)

```bash
zl -l --du --color always <tree>
eza -lg --total-size --icons always --color always <tree>
lsd -l --total-size --icon always --color always <tree>
```

| Tool | 1k files | 5k files | 10k files | Peak RSS (10k) |
| :--- | :--- | :--- | :--- | :--- |
| `zl` | `6.0 ms ± 0.3 ms` [U 0.8 / S 3.9] | `18.4 ms ± 1.2 ms` [U 1.3 / S 15.5] | `44.2 ms ± 0.5 ms` [U 2.0 / S 40.4] | `1.9 MiB` |
| `eza` | `12.5 ms ± 2.1 ms` [U 4.8 / S 7.5] | `27.2 ms ± 2.6 ms` [U 6.9 / S 20.9] | `55.1 ms ± 0.5 ms` [U 10.2 / S 46.2] | `6.4 MiB` |
| `lsd` | `10.9 ms ± 1.5 ms` [U 3.0 / S 5.9] | `24.0 ms ± 0.6 ms` [U 4.2 / S 17.7] | `51.3 ms ± 0.8 ms` [U 6.3 / S 43.1] | `6.9 MiB` |

The closest race in the bunch. At 10k files, `zl` spends `40.4 ms` out of `44.2 ms` in the kernel just walking dirs and running `stat`, so there's not much userspace overhead left to shave. Still edges both out (~16–25% faster) at `1.9 MiB` RSS.

---

## Long View + Git (`-l -g`)

```bash
zl -l -g --color always <repo>
eza -lg --git --icons always --color always <repo>
lsd -l -g --icon always --color always <repo>
```

| Tool | 500-file repo | 5,000-file repo | Peak RSS (5k) |
| :--- | :--- | :--- | :--- |
| `zl` | `12.1 ms ± 0.8 ms` [U 4.3 / S 4.8] | `18.1 ms ± 0.4 ms` [U 6.1 / S 31.8] | `7.0 MiB` |
| `eza` | `19.1 ms ± 0.4 ms` [U 10.5 / S 10.8] | `42.8 ms ± 1.0 ms` [U 16.8 / S 32.7] | `14.3 MiB` |
| `lsd` | `12.4 ms ± 0.4 ms` [U 3.9 / S 6.5] | `36.3 ms ± 0.7 ms` [U 9.9 / S 24.3] | `9.2 MiB` |

Neck and neck with `lsd` on a tiny repo (basically process startup + `git` overhead), then pulls ~2× ahead of `lsd` and ~2.4× ahead of `eza` once the repo grows to 5k tracked files.
