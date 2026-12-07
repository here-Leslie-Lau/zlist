# zlist

> A colorful `ls` alternative written in **Zig**.

[![Build Status](https://img.shields.io/badge/build-passing-brightgreen?style=flat-square)](https://github.com/here-Leslie-Lau/zlist)
[![Zig Version](https://img.shields.io/badge/zig-0.18.0_dev-orange?style=flat-square)](https://ziglang.org/)
[![License](https://img.shields.io/badge/license-MIT-blue?style=flat-square)](LICENSE)

**Note**: This is my **first CLI tool in Zig**!

I built this to learn Zig, get comfortable with manual memory management, and explore the standard library. It might not be the fastest or smallest `ls` clone (yet), but it's usable today and still getting better.

## Table of Contents

- [Features](#features)
- [Preview](#preview)
- [Installation](#installation)
- [Usage](#usage)
- [Use as a Zig Module](#module)
- [Benchmark](#benchmark)
- [Roadmap](#roadmap)
- [Contributing](#contributing)

<a id="features"></a>
## Features

Already pretty capable for a learning project:

*   **Dynamic grid layout** sized to your terminal width, plus `-1` one-per-line mode.
*   **Colors and Nerd Font icons** for common file types and languages.
*   **Long view (`-l`)** with permissions, owner, size, timestamps, and toggleable columns.
*   **Recursive directory sizes (`--du`)** for long view and size sorting.
*   **Sorting** by name, length, modification time, size, and directory grouping (`-G`).
*   **Recursive tree view (`-r`)** with optional depth limits (`-L`).
*   **Filters** by file/directory, extension, name substring, size, and modified time.
*   **Summary report (`--report`)** with file and folder counts.
*   **JSONL output (`--jsonl`)** for scripts, `jq`, and agents (with optional `-l` metadata and `--report`).
*   **Git integration** for file status in long view (`-g`) and skipping gitignored entries (`-I`).
*   **Custom icons and colors** via a `.zon` config file (`-C`).

<a id="preview"></a>
## Preview

![Preview1](pics/screenshot.png)
![Preview2](pics/screenshot2.png)
![Preview3](pics/screenshot3.png)

*(You'll need a [Nerd Font](https://www.nerdfonts.com/) in your terminal for icons to render properly.)*

<a id="installation"></a>
## Installation

### macOS

Install with Homebrew:

```bash
brew tap here-leslie-lau/tap
brew install zlist
```

### Precompiled Binaries

Grab the latest binary for your platform from the [Releases](https://github.com/here-Leslie-Lau/zlist/releases) page.

> **Note**: Windows isn't supported yet due to filesystem API differences.

### From Source

Requires `zig` (master / 0.18.0-dev).

```bash
# 1. Clone the repo
git clone git@github.com:here-Leslie-Lau/zlist.git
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
    -h, --help
            Usage: zl [OPTIONS] [PATH]...

    -l, --long
            Show the long view.

    -H, --header
            Show header in the long view.

        --no-permissions
            Hide permissions from the long view.

        --no-user
            Hide user from the long view.

        --no-group
            Hide group from the long view.

        --no-size
            Hide size from the long view.

        --no-time
            Hide time from the long view.

        --no-icon
            Hide icon from the long view.

    -a, --a
            Include hidden entries.

        --du
            Show recursive directory size in long view and size sort. This is the sum of file sizes, not the same as `du` disk usage.

    -G, --dir-grouping <DIRGROUPING>
            Group directories before or after files. Default: none. OPTIONS: none, before, after.

    -s, --sort <SORTTYPE>
            Sort results. Default: name. OPTIONS: name, length, mtime, size.

    -R, --reverse
            Reverse sort

        --size <str>...
            Filter files by size range (e.g. --size gt:10K --size lte:2M).

        --changed-within <str>
            Only show entries changed within a time range (e.g. --changed-within 7d).

    -r, --recursive
            Recurse into subdirectories. Same as -L 0.

    -L, --level <INT>
            Limit recursion depth. 0 means no limit.

        --root-display <ROOTDISPLAY>
            Changes how root dir is displayed in recursive view. Default: dot. OPTIONS: dot, name, none.

    -p, --pure
            Show names only, without colors or icons.

    -1, --oneline
            One entry per line. Ignored with -l and -r.

        --jsonl
            Output one JSON object per line.

        --color <COLORUSE>
            When to use terminal colors. Default: auto. OPTIONS: auto, always, never.

        --report
            Show a short summary of files and folders.

    -d, --dir
            Only show directories. If used with -D, both are ignored.

    -D, --no_dir
            Only show files. If used with -d, both are ignored.

    -g, --git
            Show git status in long view.

    -I, --git-ignore
            Skip entries ignored by git.

    -e, --ext <str>...
            Filter by extension (e.g. --ext zig,md,ts).

    -m, --match <str>...
            Filter names by substring (e.g. --match main,readme).

    -C, --config <str>
            Load config from a .zon file.

    <str>...
```

For common usage examples, see [zlist examples](docs/examples.md).

Icons and colors are configurable via a `.zon` file:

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

    for (files.entries()) |entry| {
        std.debug.print("{s}\n", .{entry.name});
    }
}
```

For options, ownership rules, and more examples, see [Using zlist as a module](docs/using-as-a-module.md).

<a id="benchmark"></a>
## Benchmark

`hyperfine` on macOS (Apple M4). Build: `zig build -Doptimize=ReleaseFast`.

Trying to keep the comparison fair — colored grid-style listing on all three:

```bash
zl <dir>
eza --icons always --color always --grid <dir>
lsd --color always <dir>
```

Each `<dir>` was a throwaway folder with `n` small text files (`file_0.txt` …).

| Tool | n=50 | n=500 | n=5000 | n=50000 |
| :--- | :--- | :--- | :--- | :--- |
| `zl` | `0.8 ms ± 0.4 ms` [U 0.6 / S 0.4] | `1.5 ms ± 0.1 ms` [U 0.7 / S 0.5] | `3.5 ms ± 0.1 ms` [U 1.6 / S 1.7] | `32.5 ms ± 0.6 ms` [U 15.5 / S 16.4] |
| `eza` | `3.1 ms ± 0.3 ms` [U 2.2 / S 0.8] | `4.7 ms ± 0.1 ms` [U 2.9 / S 1.4] | `19.0 ms ± 0.6 ms` [U 10.6 / S 7.7] | `179 ms ± 3.6 ms` [U 107 / S 70.7] |
| `lsd` | `3.0 ms ± 0.1 ms` [U 1.4 / S 1.4] | `13.0 ms ± 0.6 ms` [U 2.7 / S 9.9] | `114 ms ± 1.3 ms` [U 13.6 / S 100] | `1.289 s ± 0.015 s` [U 0.12 / S 1.16] |

`zl` wins every column here. Gap vs `lsd` blows up on big dirs; vs `eza` it's a steadier ~5.5×. At 50k, `zl` user time is ~16ms and system time ~16ms.

Older README numbers had `eza` stuck near ~3ms even at 50k — that was a bad run on my side (wrong flags / sloppy setup). Ignore those; this table replaces them.

Numbers move with cache, load, and FS. YMMV.

<a id="roadmap"></a>
## Roadmap

*   [x] Basic file listing & recursion
*   [x] Color output & Nerd Font icons
*   [x] Detailed file stats
*   [x] Sorting by name (default), length, and modification time
*   [x] Recursive directory traversal (`-r`)
*   [x] Depth control for recursion (`-L`)
*   [x] Clean output mode (`-p`)
*   [x] Filter by files or directories (`-d`, `-D`)
*   [x] Extension filter (`-e`, `--ext`)
*   [x] Name match filter (`-m`, `--match`)
*   [x] Smart dynamic grid layout
*   [x] Summary report (`--report`)
*   [x] Git status integration (`-g`)
*   [x] Gitignore filtering (`-I`, `--git-ignore`)
*   [x] Recursive directory size (`--du`)
*   [x] Lib API for embedding in other Zig projects
*   [x] Custom color/icon configurations (`-C`)
*   [x] JSONL output (`--jsonl`)
*   [ ] Multi-threading for faster `stat` calls

<a id="contributing"></a>
## Contributing

Got an idea? Found a bug? Open an issue or send a PR. This is a side project, and contributions are always welcome.

1.  Fork it
2.  Create a feature branch (`git checkout -b feature/cool-thing`)
3.  Commit your changes
4.  Push to the branch
5.  Open a Pull Request

---

*Built with Zig.*
