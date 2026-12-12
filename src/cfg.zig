const std = @import("std");
const Color = std.Io.Terminal.Color;

pub const ExtIcon = struct {
    ext: []const u8,
    icon: []const u8,
};

pub const ExtColor = struct {
    ext: []const u8,
    color: Color,
};

/// Runtime config loaded from a `.zon` file.
pub const Config = struct {
    dir_icon: []const u8 = " ",
    /// When set, skips the built-in map for files that didn't match `by_ext`.
    file_icon: ?[]const u8 = null,
    /// When set, used for every file symlink
    symlink_icon: ?[]const u8 = null,
    /// When set, used for every dir symlink
    dir_symlink_icon: ?[]const u8 = null,
    icon_by_ext: []const ExtIcon = &.{},

    dir_color: Color = .bright_blue,
    /// Same as `file_icon`.
    file_color: ?Color = null,
    /// Same as `symlink_icon`.
    symlink_color: ?Color = null,
    /// Same as `dir_symlink_icon`.
    dir_symlink_color: ?Color = null,
    color_by_ext: []const ExtColor = &.{},

    /// When true, inherits the icon and color for symlinks
    inherit_symlink: bool = false,
    /// When true, inherits the icon and color for dir symlinks
    inherit_dir_symlink: bool = false,
    /// Keep the old -r (recursive) and -R (reverse) short flags
    legacy_r_flag: bool = false,
};

/// ZON wire format. Every field is optional so partial files keep defaults.
const File = struct {
    icons: ?Icons = null,
    colors: ?Colors = null,
    inherit_symlink: ?bool = null,
    inherit_dir_symlink: ?bool = null,
    legacy_r_flag: ?bool = null,

    const Icons = struct {
        dir: ?[]const u8 = null,
        file: ?[]const u8 = null,
        symlink: ?[]const u8 = null,
        dir_symlink: ?[]const u8 = null,
        by_ext: ?[]const ExtIcon = null,
    };

    const Colors = struct {
        dir: ?[]const u8 = null,
        file: ?[]const u8 = null,
        symlink: ?[]const u8 = null,
        dir_symlink: ?[]const u8 = null,
        by_ext: ?[]const RawExtColor = null,
    };

    const RawExtColor = struct {
        ext: []const u8,
        color: []const u8,
    };
};

/// Returns defaults when `path` is null; otherwise reads and parses the file.
pub fn load(allocator: std.mem.Allocator, io: std.Io, path: ?[]const u8) !Config {
    const file_path = path orelse return .{};

    const source = try std.Io.Dir.cwd().readFileAllocOptions(
        io,
        file_path,
        allocator,
        .limited(1024 * 1024),
        .of(u8),
        0,
    );
    defer allocator.free(source);

    var diagnostics: std.zon.parse.Diagnostics = undefined;
    const file = std.zon.parse.fromSlice(File, .{
        .gpa = allocator,
        .arena = allocator,
        .source = source,
        .diagnostics = &diagnostics,
        .ignore_unknown_fields = true,
    }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.ParseZon => {
            diagnostics.log(file_path);
            return error.ParseZon;
        },
    };
    return try configFromFile(allocator, file);
}

fn configFromFile(allocator: std.mem.Allocator, file: File) !Config {
    var config: Config = .{};

    if (file.icons) |icons| {
        if (icons.dir) |dir| config.dir_icon = dir;
        if (icons.file) |file_icon| config.file_icon = file_icon;
        if (icons.symlink) |symlink| config.symlink_icon = symlink;
        if (icons.dir_symlink) |dir_symlink| config.dir_symlink_icon = dir_symlink;
        if (icons.by_ext) |by_ext| config.icon_by_ext = by_ext;
    }

    if (file.colors) |colors| {
        if (colors.dir) |name| config.dir_color = try parseColor(name);
        if (colors.file) |name| config.file_color = try parseColor(name);
        if (colors.symlink) |name| config.symlink_color = try parseColor(name);
        if (colors.dir_symlink) |name| config.dir_symlink_color = try parseColor(name);
        if (colors.by_ext) |entries| {
            const by_ext = try allocator.alloc(ExtColor, entries.len);
            for (entries, 0..) |entry, i| {
                by_ext[i] = .{
                    .ext = entry.ext,
                    .color = try parseColor(entry.color),
                };
            }
            config.color_by_ext = by_ext;
        }
    }

    if (file.inherit_symlink) |inherit_symlink| config.inherit_symlink = inherit_symlink;
    if (file.inherit_dir_symlink) |inherit_dir_symlink| config.inherit_dir_symlink = inherit_dir_symlink;
    if (file.legacy_r_flag) |legacy_r_flag| config.legacy_r_flag = legacy_r_flag;

    return config;
}

fn parseColor(name: []const u8) !Color {
    return std.meta.stringToEnum(Color, name) orelse error.InvalidColor;
}

test "load without path returns defaults" {
    const testing = std.testing;
    const config = try load(testing.allocator, testing.io, null);
    std.debug.print("load(null) => {any}\n", .{config});
    try expectDefaultConfig(config);
}

test "load empty zon keeps defaults" {
    const testing = std.testing;
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    const config = try loadFromData(arena.allocator(), testing.io, ".{}");
    std.debug.print("load(.{{}}) => {any}\n", .{config});
    try expectDefaultConfig(config);
}

test "load applies partial overrides" {
    const testing = std.testing;
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    const zon =
        \\.{
        \\    .icons = .{
        \\        .dir = "D ",
        \\        .symlink = "L ",
        \\        .by_ext = .{
        \\            .{ .ext = ".zig", .icon = "Z " },
        \\        },
        \\    },
        \\    .colors = .{
        \\        .file = "bright_green",
        \\        .symlink = "cyan",
        \\        .by_ext = .{
        \\            .{ .ext = ".md", .color = "bright_magenta" },
        \\        },
        \\    },
        \\}
    ;

    const config = try loadFromData(arena.allocator(), testing.io, zon);
    std.debug.print("load(partial) => {any}\n", .{config});

    try testing.expectEqualStrings("D ", config.dir_icon);
    try testing.expectEqual(@as(?[]const u8, null), config.file_icon);
    try testing.expectEqualStrings("L ", config.symlink_icon.?);
    try testing.expectEqual(@as(usize, 1), config.icon_by_ext.len);
    try testing.expectEqualStrings(".zig", config.icon_by_ext[0].ext);
    try testing.expectEqualStrings("Z ", config.icon_by_ext[0].icon);

    try testing.expectEqual(Color.bright_blue, config.dir_color);
    try testing.expectEqual(@as(?Color, .bright_green), config.file_color);
    try testing.expectEqual(@as(?Color, .cyan), config.symlink_color);
    try testing.expectEqual(@as(usize, 1), config.color_by_ext.len);
    try testing.expectEqualStrings(".md", config.color_by_ext[0].ext);
    try testing.expectEqual(Color.bright_magenta, config.color_by_ext[0].color);
}

test "load rejects unknown color names" {
    const testing = std.testing;
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    const zon =
        \\.{
        \\    .colors = .{
        \\        .dir = "not_a_color",
        \\    },
        \\}
    ;

    try testing.expectError(error.InvalidColor, loadFromData(arena.allocator(), testing.io, zon));
}

fn expectDefaultConfig(config: Config) !void {
    const testing = std.testing;
    try testing.expectEqualStrings(" ", config.dir_icon);
    try testing.expectEqual(@as(?[]const u8, null), config.file_icon);
    try testing.expectEqual(@as(?[]const u8, null), config.symlink_icon);
    try testing.expectEqual(@as(usize, 0), config.icon_by_ext.len);
    try testing.expectEqual(Color.bright_blue, config.dir_color);
    try testing.expectEqual(@as(?Color, null), config.file_color);
    try testing.expectEqual(@as(?Color, null), config.symlink_color);
    try testing.expectEqual(@as(usize, 0), config.color_by_ext.len);
}

fn loadFromData(allocator: std.mem.Allocator, io: std.Io, data: []const u8) !Config {
    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();

    try tmp_dir.dir.writeFile(io, .{
        .sub_path = "zlist.zon",
        .data = data,
    });

    var path_buf: [std.Io.Dir.max_path_bytes]u8 = undefined;
    const path_len = try tmp_dir.dir.realPathFile(io, "zlist.zon", &path_buf);
    return load(allocator, io, path_buf[0..path_len]);
}
