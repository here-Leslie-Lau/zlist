const std = @import("std");

const clap = @import("clap");
const zlist = @import("zlist");

const cfg = @import("cfg.zig");
const cli_args = @import("cli_args.zig");
const jsonl = @import("jsonl.zig");
const render = @import("render.zig");

var threaded: std.Io.Threaded = undefined;

// Flag specs only; user-facing descriptions live in `help_text`.
const params_desc =
    \\-h, --help
    \\-l, --long
    \\-H, --header
    \\    --no-permissions
    \\    --no-user
    \\    --no-group
    \\    --no-size
    \\    --no-time
    \\    --no-icon
    \\-a, --a
    \\    --du
    \\-G, --dir-grouping <DIRGROUPING>
    \\-s, --sort <SORTTYPE>
    \\-r
    \\    --reverse
    \\    --size <str>...
    \\    --changed-within <str>
    \\-R
    \\    --recursive
    \\-L, --level <INT>
    \\    --root-display <ROOTDISPLAY>
    \\-p, --pure
    \\-1, --oneline
    \\    --jsonl
    \\    --exit-status
    \\    --color <COLORUSE>
    \\    --report
    \\-d, --dir
    \\-D, --no_dir
    \\-g, --git
    \\-I, --git-ignore
    \\-e, --ext <str>...
    \\-m, --match <str>...
    \\-C, --config <str>
    \\<str>...
    \\
;

const help_text =
    \\Usage: zl [OPTIONS] [PATH]...
    \\
    \\View:
    \\  -l, --long                   Show detailed long view
    \\  -H, --header                 Show column headers in long view
    \\  -g, --git                    Show git status in long view
    \\      --du                     Show recursive dir sizes (sum of files, not disk usage)
    \\      --no-permissions         Hide permissions column
    \\      --no-user                Hide user column
    \\      --no-group               Hide group column
    \\      --no-size                Hide size column
    \\      --no-time                Hide time column
    \\      --no-icon                Hide icons in long view
    \\
    \\Filter:
    \\  -a, --a                      Include hidden entries
    \\  -d, --dir                    Show directories only (ignored with -D)
    \\  -D, --no_dir                 Show files only (ignored with -d)
    \\  -I, --git-ignore             Skip gitignored entries
    \\  -e, --ext <EXT>...           Exclude files by extension (e.g. zig,md,ts)
    \\  -m, --match <TEXT>...        Match names by substring (e.g. main,readme)
    \\      --size <RANGE>...        Filter by size (e.g. gt:10K, lte:2M)
    \\      --changed-within <SPAN>  Show entries changed within a time span (e.g. 7d, 12h)
    \\
    \\Sort:
    \\  -s, --sort <BY>              Sort by: name, length, mtime, size [default: name]
    \\  -r, --reverse                Reverse sort order
    \\  -G, --dir-grouping <POS>     Group dirs: none, before, after [default: none]
    \\
    \\Recursion:
    \\  -R, --recursive              Recurse into subdirectories (same as -L 0)
    \\  -L, --level <N>              Max recursion depth (0 = unlimited)
    \\      --root-display <STYLE>   Root label in tree view: dot, name, none [default: dot]
    \\
    \\Output:
    \\  -1, --oneline                One entry per line (ignored with -l and -R)
    \\      --jsonl                  One JSON object per line
    \\      --exit-status            Exit with status 1 if no entries match
    \\  -p, --pure                   Plain names only, no colors or icons
    \\      --color <WHEN>           Color output: auto, always, never [default: auto]
    \\      --report                 Show file and folder totals
    \\  -C, --config <FILE>          Load config from a .zon file
    \\  -h, --help                   Show this help
    \\
;

// Exit codes follow grep-style conventions: 0 ok, 1 no match, 2 error.
const ExitCode = enum(u8) {
    ok = 0,
    no_match = 1,
    err = 2,
};

fn resolveExitCode(had_error: bool, exit_status: bool, matched: bool) u8 {
    if (had_error) return @backingInt(ExitCode.err);
    if (exit_status and !matched) return @backingInt(ExitCode.no_match);
    return @backingInt(ExitCode.ok);
}

pub fn main(init: std.process.Init.Minimal) !u8 {
    // get allocator (c_allocator and arena allocator)
    const c_allocator = std.heap.c_allocator;
    var arena_impl = std.heap.ArenaAllocator.init(c_allocator);
    defer arena_impl.deinit();
    const allocator = arena_impl.allocator();

    // get io
    threaded = std.Io.Threaded.init(c_allocator, .{});
    defer threaded.deinit();
    const io = threaded.io();

    // parsers
    const parsers = comptime .{
        .str = clap.parsers.string,
        .DIRGROUPING = clap.parsers.enumeration(zlist.DirGrouping),
        .SORTTYPE = clap.parsers.enumeration(zlist.SortType),
        .INT = clap.parsers.int(i8, 10),
        .ROOTDISPLAY = clap.parsers.enumeration(render.RootDisplay),
        .COLORUSE = clap.parsers.enumeration(render.ColorUse),
    };

    // parse command line arguments
    var diag = clap.Diagnostic{};
    const params = comptime clap.parseParamsComptime(params_desc);
    const res = clap.parse(
        clap.Help,
        &params,
        parsers,
        init.args,
        .{
            .allocator = allocator,
            .diagnostic = &diag,
        },
    ) catch |err| {
        try diag.reportToFile(io, .stderr(), err);
        std.debug.print("\nRun --help for usage information.\n", .{});
        return @backingInt(ExitCode.err);
    };

    if (res.args.help != 0) {
        try printHelp(io);
        return @backingInt(ExitCode.ok);
    }

    const config = cfg.load(allocator, io, res.args.config) catch |err| {
        if (res.args.config) |config_path| {
            std.debug.print("zl: failed to load config '{s}': {s}\n", .{ config_path, @errorName(err) });
        } else {
            std.debug.print("zl: failed to load config: {s}\n", .{@errorName(err)});
        }
        return @backingInt(ExitCode.err);
    };

    const cli = cli_args.parseCliConfig(allocator, res, config.legacy_r_flag) catch |err| switch (err) {
        error.InvalidChangedWithin => {
            printInvalidChangedWithin();
            return @backingInt(ExitCode.err);
        },
        error.InvalidSize => {
            printInvalidSize();
            return @backingInt(ExitCode.err);
        },
        error.ConflictingSizeRange => {
            printConflictingSizeRange();
            return @backingInt(ExitCode.err);
        },
        else => return err,
    };

    var file_paths = try std.ArrayList([]const u8).initCapacity(allocator, cli.paths.len);
    var dir_paths = try std.ArrayList([]const u8).initCapacity(allocator, cli.paths.len);
    var had_error = false;

    const cwd = std.Io.Dir.cwd();
    for (cli.paths) |path| {
        const opened = cwd.openDir(io, path, .{ .iterate = true }) catch |err| switch (err) {
            error.NotDir => {
                try file_paths.append(allocator, path);
                continue;
            },
            error.FileNotFound => {
                std.debug.print("zl: path not found: {s}\n", .{path});
                had_error = true;
                continue;
            },
            else => return err,
        };
        opened.close(io);
        try dir_paths.append(allocator, path);
    }

    const stdout_file = std.Io.File.stdout();
    if (cli.output_mode == .jsonl) {
        const matched = try runJsonl(c_allocator, allocator, io, stdout_file, &cli, file_paths.items, dir_paths.items, &had_error);
        return resolveExitCode(had_error, cli.exit_status, matched);
    }

    var listed_anything = false;
    var matched = false;

    if (file_paths.items.len > 0) {
        var opt = cli.opt;
        opt.path = file_paths.items[0];
        var files = try zlist.Files.initFromPaths(c_allocator, io, file_paths.items, opt);
        defer files.deinit();
        if (try printFiles(io, stdout_file, &cli, opt, config, &files, null)) {
            matched = true;
        }
        listed_anything = true;
    }

    const show_dir_header = file_paths.items.len > 0 or dir_paths.items.len > 1;
    for (dir_paths.items) |path| {
        var opt = cli.opt;
        opt.path = path;

        if (show_dir_header) {
            try printPathHeader(io, stdout_file, path, listed_anything);
        }

        const dir = cwd.openDir(io, path, .{ .iterate = true }) catch |err| switch (err) {
            error.FileNotFound => {
                std.debug.print("zl: path not found: {s}\n", .{path});
                had_error = true;
                continue;
            },
            error.NotDir => {
                std.debug.print("zl: not a directory: {s}\n", .{path});
                had_error = true;
                continue;
            },
            else => return err,
        };
        defer dir.close(io);

        if (try runForDirectory(c_allocator, io, stdout_file, &cli, opt, config, dir)) {
            matched = true;
        }
        listed_anything = true;
    }

    return resolveExitCode(had_error, cli.exit_status, matched);
}

fn runJsonl(
    backing_allocator: std.mem.Allocator,
    allocator: std.mem.Allocator,
    io: std.Io,
    stdout_file: std.Io.File,
    cli: *const cli_args.CliConfig,
    file_paths: []const []const u8,
    dir_paths: []const []const u8,
    had_error: *bool,
) !bool {
    var stdout_buf: [8192]u8 = undefined;
    var stdout_writer = stdout_file.writer(io, &stdout_buf);
    const writer = &stdout_writer.interface;

    const detail: ?jsonl.DetailOptions = if (cli.opt.show_detail) .{
        .permissions = cli.long_view_opt.show_permissions,
        .user = cli.long_view_opt.show_user,
        .group = cli.long_view_opt.show_group,
        .size = cli.long_view_opt.show_size,
        .time = cli.long_view_opt.show_time,
    } else null;

    var report: jsonl.ReportTotals = .{};

    if (file_paths.len > 0) {
        var opt = cli.opt;
        opt.path = file_paths[0];
        var files = try zlist.Files.initFromPaths(backing_allocator, io, file_paths, opt);
        defer files.deinit();

        try jsonl.writeExplicitFiles(writer, files, detail, &report);
    }

    const cwd = std.Io.Dir.cwd();
    for (dir_paths) |path| {
        var opt = cli.opt;
        opt.path = path;

        const dir = cwd.openDir(io, path, .{ .iterate = true }) catch |err| switch (err) {
            error.FileNotFound => {
                std.debug.print("zl: path not found: {s}\n", .{path});
                had_error.* = true;
                continue;
            },
            error.NotDir => {
                std.debug.print("zl: not a directory: {s}\n", .{path});
                had_error.* = true;
                continue;
            },
            else => return err,
        };
        defer dir.close(io);

        var files = try zlist.Files.init(backing_allocator, io, dir, opt);
        defer files.deinit();

        if (opt.recursive) {
            try jsonl.writeRecursive(backing_allocator, writer, &files, dir, path, detail, &report);
        } else {
            try jsonl.writeDir(allocator, writer, files, path, detail, &report);
        }
    }

    if (cli.opt.report) {
        try jsonl.writeReport(writer, report);
    }

    try writer.flush();
    // ReportTotals only counts emitted non-traversal entries, ignoring --report itself.
    return report.folders + report.files > 0;
}

fn printPathHeader(io: std.Io, stdout_file: std.Io.File, path: []const u8, blank_line: bool) !void {
    var header_buf: [512]u8 = undefined;
    var header_writer = stdout_file.writer(io, &header_buf);

    if (blank_line) {
        try header_writer.interface.writeAll("\n");
    }

    try header_writer.interface.print("{s}:\n", .{path});
    try header_writer.interface.flush();
}

inline fn runForDirectory(
    allocator: std.mem.Allocator,
    io: std.Io,
    stdout_file: std.Io.File,
    cli: *const cli_args.CliConfig,
    opt: zlist.FilesOptions,
    config: cfg.Config,
    dir: std.Io.Dir,
) !bool {
    var files = try zlist.Files.init(allocator, io, dir, opt);
    defer files.deinit();

    return printFiles(io, stdout_file, cli, opt, config, &files, dir);
}

fn printFiles(
    io: std.Io,
    stdout_file: std.Io.File,
    cli: *const cli_args.CliConfig,
    opt: zlist.FilesOptions,
    config: cfg.Config,
    files: *zlist.Files,
    dir: ?std.Io.Dir,
) !bool {
    if (files.entries().len == 0) {
        try printNoFiles(io, stdout_file);
        return false;
    }

    var stdout_buf: [32 * 1024]u8 = undefined;
    var stdout_writer = stdout_file.writer(io, &stdout_buf);
    const term = try render.getTerminal(io, &stdout_writer.interface, stdout_file, cli.color_use);
    var matched = true;

    switch (cli.output_mode) {
        .detail => switch (cli.pure) {
            true => try render.listDetail(files.*, term, .{ .pure = true }, cli.long_view_opt, config),
            false => try render.listDetail(files.*, term, .{ .pure = false }, cli.long_view_opt, config),
        },
        .recursive, .recursive_detail => |mode| if (dir) |opened_dir| {
            var root_dir_buf: [std.Io.Dir.max_path_bytes]u8 = undefined;
            const root_dir: []const u8 = if (cli.root_display == .name) blk: {
                const len = try std.Io.Dir.cwd().realPathFile(io, opt.path, &root_dir_buf);
                break :blk std.fs.path.basename(root_dir_buf[0..len]);
            } else "";

            matched = if (mode == .recursive_detail) switch (cli.pure) {
                true => try render.listRecursiveDetail(root_dir, files, term, opened_dir, .{ .pure = true }, cli.long_view_opt, cli.root_display, config),
                false => try render.listRecursiveDetail(root_dir, files, term, opened_dir, .{ .pure = false }, cli.long_view_opt, cli.root_display, config),
            } else switch (cli.pure) {
                true => try render.listRecursive(root_dir, files, term, "", true, opened_dir, .{ .pure = true }, cli.root_display, config),
                false => try render.listRecursive(root_dir, files, term, "", true, opened_dir, .{ .pure = false }, cli.root_display, config),
            };
            // Filtered recursive runs skip printing the root when nothing matches.
            if (!matched) {
                try printNoFiles(io, stdout_file);
                return false;
            }
        } else if (mode == .recursive_detail) switch (cli.pure) {
            true => try render.listDetail(files.*, term, .{ .pure = true }, cli.long_view_opt, config),
            false => try render.listDetail(files.*, term, .{ .pure = false }, cli.long_view_opt, config),
        } else switch (cli.pure) {
            true => try render.list(files.*, term, stdout_file.handle, .{ .pure = true }, config),
            false => try render.list(files.*, term, stdout_file.handle, .{ .pure = false }, config),
        },
        .oneline => switch (cli.pure) {
            true => try render.listOneline(files.*, term, .{ .pure = true }, config),
            false => try render.listOneline(files.*, term, .{ .pure = false }, config),
        },
        .grid => switch (cli.pure) {
            true => try render.list(files.*, term, stdout_file.handle, .{ .pure = true }, config),
            false => try render.list(files.*, term, stdout_file.handle, .{ .pure = false }, config),
        },
        .jsonl => unreachable,
    }

    if (opt.report) {
        // print report
        try render.printReport(files.*, &stdout_writer.interface);
    }

    try stdout_writer.interface.flush();
    return matched;
}

fn printHelp(io: std.Io) !void {
    var buf: [2048]u8 = undefined;
    var writer = std.Io.File.stdout().writer(io, &buf);
    try writer.interface.writeAll(help_text);
    try writer.interface.flush();
}

fn printNoFiles(io: std.Io, stdout_file: std.Io.File) !void {
    var stdout_buf: [256]u8 = undefined;
    var stdout_writer = stdout_file.writer(io, &stdout_buf);

    try stdout_writer.interface.print(comptime "\n\x1b[93m No files to show.\x1b[0m\n", .{});
    try stdout_writer.interface.flush();
}

fn printInvalidChangedWithin() void {
    std.debug.print(
        "zl: invalid value for --changed-within\nexpected format: 30s, 15m, 12h, 7d, 2w\nsupported units: s, m, h, d, w\n",
        .{},
    );
}

fn printInvalidSize() void {
    std.debug.print(
        "zl: invalid value for --size\nexpected format: gt:10K, lte:2M, eq:512B\nsupported operators: gt, gte, lt, lte, eq\nsupported units: B, K, M, G, T\n",
        .{},
    );
}

fn printConflictingSizeRange() void {
    std.debug.print(
        "zl: conflicting --size filters\nminimum size cannot be greater than maximum size\n",
        .{},
    );
}

test {
    _ = @import("zlist");
    _ = @import("jsonl.zig");
    _ = @import("render.zig");
    _ = @import("cfg.zig");

    std.testing.refAllDecls(@This());
}
