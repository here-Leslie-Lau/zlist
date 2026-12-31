# zlist

> A colorful `ls` alternative written in **Zig**.

[![Build Status](https://img.shields.io/badge/build-passing-brightgreen?style=flat-square)](https://github.com/here-Leslie-Lau/zlist)
[![Zig Version](https://img.shields.io/badge/zig-0.18.0_dev-orange?style=flat-square)](https://ziglang.org/)
[![License](https://img.shields.io/badge/license-MIT-blue?style=flat-square)](LICENSE)

I started this project to learn Zig and get familiar with manual memory management.

## Table of Contents

- [Preview](#preview)
- [Features](#features)
- [Installation](#installation)
- [Usage](#usage)
- [Use as a Zig Module](#module)
- [Benchmark](#benchmark)
- [Contributing](#contributing)

<a id="preview"></a>
## Preview

![Preview1](pics/screenshot.png)
![Preview2](pics/screenshot2.png)
![Preview3](pics/screenshot3.png)

*(You'll need a [Nerd Font](https://www.nerdfonts.com/) in your terminal for icons to render properly.)*

<a id="features"></a>
## Features

*   **Dynamic grid layout** sized to your terminal width, plus `-1` one-per-line mode.
*   **Colors and Nerd Font icons** for common file types and languages.
*   **Long view (`-l`)** with permissions, owner, size, timestamps, and toggleable columns.
*   **Recursive directory sizes (`--du`)** for long view and size sorting.
*   **Sorting** by name, length, modification time, size, and directory grouping (`-G`).
*   **Recursive tree view (`-R`)** with optional depth limits (`-L`).
*   **Filters** by file/directory, extension, name substring, size, and modified time.
*   **Summary report (`--report`)** with file and folder counts.
*   **JSONL output (`--jsonl`)** for scripts, `jq`, and agents (with optional `-l` and `-g` metadata, and `--report`).
*   **Script-friendly exit status (`--exit-status`)** returning `1` when nothing matches (works in all modes) and `2` on errors.
*   **Git integration** for file status in long view (`-g`) and skipping gitignored entries (`-I`).
*   **Custom icons and colors** via a `.zon` config file (`-C`).

<a id="installation"></a>
## Installation

### macOS

Install with Homebrew:

```bash
brew tap here-leslie-lau/tap
brew install zlist
```

### Arch Linux (AUR)

Install the community-maintained [`zlist-bin`](https://aur.archlinux.org/packages/zlist-bin) package with an AUR helper:

```bash
yay -S zlist-bin
# or
paru -S zlist-bin
```

### Precompiled Binaries

Grab the latest binary for your platform from the [Releases](https://github.com/here-Leslie-Lau/zlist/releases) page.

> **Note**: Windows is not supported. Use WSL instead.

### From Source

Requires `zig` (master / 0.18.0-dev).

```bash
# 1. Clone the repo
git clone https://github.com/here-Leslie-Lau/zlist.git
cd zlist

# 2. Build in release mode (ReleaseFast, ReleaseSafe, or ReleaseSmall)
zig build -Doptimize=ReleaseFast

# 3. Run it (optionally add it to your PATH)
./zig-out/bin/zl
```

<a id="usage"></a>
## Usage

```bash
zl [OPTIONS] [PATH]...
```

```bash
$ zl --help
Usage: zl [OPTIONS] [PATH]...

View:
  -l, --long                   Show detailed long view
  -H, --header                 Show column headers in long view
  -g, --git                    Show git status in long view
      --du                     Show recursive dir sizes (sum of files, not disk usage)
      --no-permissions         Hide permissions column
      --no-user                Hide user column
      --no-group               Hide group column
      --no-size                Hide size column
      --no-time                Hide time column
      --no-icon                Hide icons in long view

Filter:
  -a, --a                      Include hidden entries
  -d, --dir                    Show directories only (ignored with -D)
  -D, --no_dir                 Show files only (ignored with -d)
  -I, --git-ignore             Skip gitignored entries
  -e, --ext <EXT>...           Exclude files by extension (e.g. zig,md,ts)
  -m, --match <TEXT>...        Match names by substring (e.g. main,readme)
      --size <RANGE>...        Filter by size (e.g. gt:10K, lte:2M)
      --changed-within <SPAN>  Show entries changed within a time span (e.g. 7d, 12h)

Sort:
  -s, --sort <BY>              Sort by: name, length, mtime, size [default: name]
  -r, --reverse                Reverse sort order
  -G, --dir-grouping <POS>     Group dirs: none, before, after [default: none]

Recursion:
  -R, --recursive              Recurse into subdirectories (same as -L 0)
  -L, --level <N>              Max recursion depth (0 = unlimited)
      --root-display <STYLE>   Root label in tree view: dot, name, none [default: dot]

Output:
  -1, --oneline                One entry per line (ignored with -l and -R)
      --jsonl                  One JSON object per line
      --exit-status            Exit with status 1 if no entries match
  -p, --pure                   Plain names only, no colors or icons
      --color <WHEN>           Color output: auto, always, never [default: auto]
      --report                 Show file and folder totals
  -C, --config <FILE>          Load config from a .zon file
  -h, --help                   Show this help
```

For common usage examples, see [zlist examples](docs/examples.md).

Icons, colors, and a few CLI options can be set in a `.zon` file:

```bash
zl -C zlist.zon
```

See [config](docs/config.md) for a sample file.

<a id="module"></a>
## Use as a Zig Module

`zlist` can also be used from another Zig project when you want the listing data without the CLI output.

Add it with Zig's package manager:

```bash
zig fetch --save git+https://github.com/here-Leslie-Lau/zlist
```

Then expose the module in your `build.zig`:

```zig
const zlist_dep = b.dependency("zlist", .{
    .target = target,
    .optimize = optimize,
});

exe.root_module.addImport("zlist", zlist_dep.module("zlist"));
```

Use it from code:

```zig
const std = @import("std");
const zlist = @import("zlist");

fn printNames(allocator: std.mem.Allocator, io: std.Io, dir: std.Io.Dir) !void {
    var files = try zlist.Files.init(allocator, io, dir, .{ .path = "." });
    defer files.deinit();

    for (0..files.len()) |i| {
        const entry = files.get(i);
        std.debug.print("{s}\n", .{entry.name});
    }
}
```

For options, ownership rules, and more examples, see [Using zlist as a module](docs/using-as-a-module.md).

<a id="benchmark"></a>
## Benchmark

`hyperfine 2.0.0` on macOS (Apple M4). Build: `zig build -Doptimize=ReleaseFast`, up against `eza v0.23.5` and `lsd 1.2.0`.

Colors and icons are forced on across all three tools, and `eza` gets `-g` in long views so everyone renders the same columns (perms, user, group, size, mtime, icon, name). `zl -R` prints a tree, so it's matched against `eza -T` and `lsd --tree`.

### Mode overview

| Mode | Workload | `zl` | `eza` | `lsd` |
| :--- | :--- | :--- | :--- | :--- |
| Grid | 5,000 flat files | `4.1 ms` | `27.8 ms` (6.8×) | `148.7 ms` (36.5×) |
| Long (`-l`) | 5,000 flat files | `16.4 ms` | `90.0 ms` (5.5×) | `173.2 ms` (10.6×) |
| Tree (`-R`) | 10,000 nested files | `19.8 ms` | `134.7 ms` (6.8×) | `369.2 ms` (18.7×) |
| Tree + Long (`-l -R`) | 10,000 nested files | `50.0 ms` | `283.0 ms` (5.7×) | `425.1 ms` (8.5×) |
| Dir sizes (`-l --du`) | 10,000 nested files | `52.9 ms` | `61.4 ms` (1.2×) | `58.2 ms` (1.1×) |
| Long + Git (`-l -g`) | 5,000-file git repo | `19.0 ms` | `43.2 ms` (2.3×) | `35.4 ms` (1.9×) |

### Grid scaling

Throwaway flat folders with `n` small text files (`file_0.txt` …):

| Tool | n=50 | n=500 | n=5000 | n=50000 |
| :--- | :--- | :--- | :--- | :--- |
| `zl` | `1.4 ms ± 0.4 ms` | `1.5 ms ± 0.1 ms` | `4.1 ms ± 0.3 ms` | `30.4 ms ± 0.1 ms` |
| `eza` | `6.4 ms ± 1.6 ms` | `7.1 ms ± 0.8 ms` | `27.8 ms ± 1.3 ms` | `250.1 ms ± 3.7 ms` |
| `lsd` | `4.4 ms ± 0.6 ms` | `17.8 ms ± 1.5 ms` | `148.7 ms ± 1.9 ms` | `1.685 s ± 0.026 s` |

Not bad for a learning project.

For more details, see [docs/benchmark.md](docs/benchmark.md). Numbers shift with OS cache, CPU load, and filesystem — YMMV.

<a id="contributing"></a>
## Contributing

Issues and PRs are welcome. For larger changes, please open an issue first so we can discuss the implementation.
