const std = @import("std");
const zlist = @import("zlist");

pub const DetailOptions = struct {
    permissions: bool = true,
    user: bool = true,
    group: bool = true,
    size: bool = true,
    time: bool = true,
};

pub const ReportTotals = struct {
    folders: usize = 0,
    files: usize = 0,

    fn record(self: *ReportTotals, entry: zlist.File) void {
        if (entry.is_dir) {
            self.folders += 1;
        } else {
            self.files += 1;
        }
    }
};

/// Write explicit file operands, keeping the given path and splitting out the basename.
pub fn writeExplicitFiles(
    writer: *std.Io.Writer,
    files: zlist.Files,
    detail: ?DetailOptions,
    report: *ReportTotals,
) !void {
    for (0..files.len()) |i| {
        const entry = files.get(i);
        if (entry.traversal_only) continue;

        const name = std.fs.path.basename(entry.name);
        try writeEntry(writer, entry.name, name, entry, files, detail);
        report.record(entry);
    }
}

/// Write a single directory listing, prefixed with `root_path`.
pub fn writeDir(
    allocator: std.mem.Allocator,
    writer: *std.Io.Writer,
    files: zlist.Files,
    root_path: []const u8,
    detail: ?DetailOptions,
    report: *ReportTotals,
) !void {
    var path_buf: std.ArrayList(u8) = .empty;
    defer path_buf.deinit(allocator);

    try path_buf.appendSlice(allocator, normalizePrefix(root_path));

    for (0..files.len()) |i| {
        const entry = files.get(i);
        if (entry.traversal_only) continue;

        const saved_len = path_buf.items.len;
        defer path_buf.items.len = saved_len;

        try appendSegment(allocator, &path_buf, entry.name);
        try writeEntry(writer, path_buf.items, entry.name, entry, files, detail);
        report.record(entry);
    }
}

/// Walk a directory tree and emit one JSON object per matched entry.
pub fn writeRecursive(
    backing_allocator: std.mem.Allocator,
    writer: *std.Io.Writer,
    files: *zlist.Files,
    dir: std.Io.Dir,
    root_path: []const u8,
    detail: ?DetailOptions,
    report: *ReportTotals,
) !void {
    var path_buf: std.ArrayList(u8) = .empty;
    defer path_buf.deinit(backing_allocator);

    try path_buf.appendSlice(backing_allocator, normalizePrefix(root_path));
    try walkDir(backing_allocator, writer, files, dir, &path_buf, detail, report);
}

/// Write a trailing summary line for `--report`.
pub fn writeReport(writer: *std.Io.Writer, report: ReportTotals) !void {
    var jw: std.json.Stringify = .{ .writer = writer };
    try jw.beginObject();

    try jw.objectField("type");
    try jw.write("report");

    try jw.objectField("total");
    try jw.write(report.folders + report.files);

    try jw.objectField("folders");
    try jw.write(report.folders);

    try jw.objectField("files");
    try jw.write(report.files);

    try jw.endObject();
    try writer.writeByte('\n');
}

fn walkDir(
    backing_allocator: std.mem.Allocator,
    writer: *std.Io.Writer,
    files: *zlist.Files,
    dir: std.Io.Dir,
    path_buf: *std.ArrayList(u8),
    detail: ?DetailOptions,
    report: *ReportTotals,
) !void {
    if (files.recursionLimitReached()) return;

    const can_descend = files.canRecurseIntoChildren();

    for (0..files.len()) |i| {
        const entry = files.get(i);
        const saved_len = path_buf.items.len;
        defer path_buf.items.len = saved_len;

        try appendSegment(backing_allocator, path_buf, entry.name);

        // Dirs kept only to reach matching descendants shouldn't show up in output.
        if (!entry.traversal_only) {
            try writeEntry(writer, path_buf.items, entry.name, entry, files.*, detail);
            report.record(entry);
        }

        if (!entry.is_dir or !can_descend) continue;

        const sub_dir = dir.openDir(files.io, entry.name, .{ .iterate = true }) catch |err| {
            // Keep errors off stdout so downstream JSONL parsers don't choke.
            std.debug.print("zl: cannot open directory '{s}': {s}\n", .{ path_buf.items, @errorName(err) });
            continue;
        };
        defer sub_dir.close(files.io);

        var sub_arena = std.heap.ArenaAllocator.init(backing_allocator);
        defer sub_arena.deinit();

        var sub_files = zlist.Files.init(sub_arena.allocator(), files.io, sub_dir, files.options()) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => {
                std.debug.print("zl: cannot read directory '{s}': {s}\n", .{ path_buf.items, @errorName(err) });
                continue;
            },
        };
        sub_files.setRecursionLevel(files.nextRecursionLevel());

        try walkDir(backing_allocator, writer, &sub_files, sub_dir, path_buf, detail, report);
    }
}

fn writeEntry(
    writer: *std.Io.Writer,
    path: []const u8,
    name: []const u8,
    entry: zlist.File,
    files: zlist.Files,
    detail: ?DetailOptions,
) !void {
    var jw: std.json.Stringify = .{ .writer = writer };
    try jw.beginObject();

    try jw.objectField("path");
    try jw.write(path);

    try jw.objectField("name");
    try jw.write(name);

    try jw.objectField("kind");
    try jw.write(kindName(entry.effectiveKind()));

    if (detail) |opts| {
        const has_stat = entry.stat_t != null;

        if (opts.permissions) {
            var perm_buf: [10]u8 = undefined;
            const perms: ?[]const u8 = if (has_stat) entry.getPermissions(&perm_buf) else null;
            try jw.objectField("permissions");
            try jw.write(perms);
        }

        if (opts.user) {
            const user: ?[]const u8 = if (has_stat) entry.username else null;
            try jw.objectField("user");
            try jw.write(user);
        }

        if (opts.group) {
            const group: ?[]const u8 = if (has_stat) entry.groupname else null;
            try jw.objectField("group");
            try jw.write(group);
        }

        if (opts.size) {
            try jw.objectField("size");
            try jw.write(entry.effectiveSize());
        }

        if (opts.time) {
            try jw.objectField("mtime");
            try jw.write(entry.mtimeSeconds());
        }

        if (files.hasGitStatus()) {
            try jw.objectField("git");
            try jw.write(files.gitStatus(entry.name));
        }

        if (entry.symlink_target) |target| {
            try jw.objectField("symlink_target");
            try jw.write(target);
        }
    }

    try jw.endObject();
    try writer.writeByte('\n');
}

fn kindName(kind: std.Io.File.Kind) []const u8 {
    return switch (kind) {
        .file => "file",
        .directory => "dir",
        .sym_link => "symlink",
        .unix_domain_socket => "socket",
        .character_device => "char_device",
        .block_device => "block_device",
        .named_pipe => "fifo",
        else => "other",
    };
}

fn normalizePrefix(raw: []const u8) []const u8 {
    var p = raw;
    while (p.len > 1 and p[p.len - 1] == '/') {
        p = p[0 .. p.len - 1];
    }

    // Default "." shouldn't turn every path into "./foo".
    if (std.mem.eql(u8, p, ".")) return "";
    return p;
}

fn appendSegment(allocator: std.mem.Allocator, buf: *std.ArrayList(u8), segment: []const u8) !void {
    if (buf.items.len > 0 and buf.items[buf.items.len - 1] != '/') {
        try buf.append(allocator, '/');
    }
    try buf.appendSlice(allocator, segment);
}
