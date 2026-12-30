const std = @import("std");
const Terminal = std.Io.Terminal;

const zlist = @import("zlist");

const cfg = @import("cfg.zig");

/// The render options that are determined at compile time.
const ModeOptionsComptime = struct {
    const Self = @This();
    pure: bool = false,

    pub inline fn initPure() Self {
        return comptime Self{
            .pure = true,
        };
    }
};

pub const LongViewOptions = struct {
    header: bool = false,
    show_permissions: bool = true,
    show_user: bool = true,
    show_group: bool = true,
    show_size: bool = true,
    show_time: bool = true,
    show_icon: bool = true,
};

pub const RootDisplay = enum {
    /// displays a dot
    dot,
    /// displays the root dir name
    name,
    /// root dir is not displayed and first level is not indented
    none,
};

pub const ColorUse = enum {
    auto,
    always,
    never,
};

const icon_inventory = std.StaticStringMap([]const u8).initComptime(.{
    .{ ".zig", " " },
    .{ ".zon", " " },
    .{ ".go", " " },
    .{ ".rs", " " },
    .{ ".c", " " },
    .{ ".cpp", " " },
    .{ ".h", " " },
    .{ ".js", " " },
    .{ ".ts", " " },
    .{ ".py", " " },
    .{ ".java", " " },
    .{ ".md", " " },
    .{ ".txt", " " },
    .{ ".png", " " },
    .{ ".jpg", " " },
    .{ ".jpeg", " " },
    .{ ".gif", " " },
    .{ ".sh", " " },
    // default file icon
    .{ "", " " },
});

const color_inventory = std.StaticStringMap(Terminal.Color).initComptime(.{
    .{ ".md", Terminal.Color.bright_magenta },
    .{ ".png", Terminal.Color.bright_cyan },
    .{ ".jpg", Terminal.Color.bright_cyan },
    .{ ".jpeg", Terminal.Color.bright_cyan },
    .{ ".gif", Terminal.Color.bright_cyan },
    .{ ".sh", Terminal.Color.bright_green },
    .{ "", Terminal.Color.bright_yellow },
});

/// list files in simple mode
pub fn list(
    files: zlist.Files,
    term: Terminal,
    handle: std.Io.File.Handle,
    comptime mode_opt: ModeOptionsComptime,
    config: cfg.Config,
) !void {
    const term_width = getTerminalWidth(handle);

    const entries = files.liteEntries();
    const total_items = entries.len;

    if (total_items == 0) {
        return;
    }

    // Max possible columns (assuming each item is at least 1 char + padding)
    const MAX_COLS: usize = 512;
    var max_possible_cols = term_width / 3;
    if (max_possible_cols == 0) {
        max_possible_cols = 1;
    }
    if (max_possible_cols > MAX_COLS) {
        max_possible_cols = MAX_COLS;
    }
    if (max_possible_cols > total_items) {
        max_possible_cols = total_items;
    }

    var optimal_cols: usize = 1;
    var optimal_rows: usize = total_items;
    var col_widths: [MAX_COLS]usize = undefined;
    var final_col_widths: [MAX_COLS]usize = undefined;

    var current_cols = max_possible_cols;
    while (current_cols > 1) : (current_cols -= 1) {
        // rows = cell(total_items / cols)
        const rows = (total_items + current_cols - 1) / current_cols;
        @memset(col_widths[0..current_cols], 0);

        var total_width: usize = 0;
        var valid = true;

        for (0..current_cols) |c| {
            for (0..rows) |r| {
                const idx = c * rows + r;
                if (idx >= total_items) continue;

                const item = entries[idx];
                // visual length: pure mode has 2 space prefix. normal mode has 2 space + icon(2) = 4.
                const item_len = if (mode_opt.pure) item.name.len + 2 else item.name.len + 4;

                if (item_len > col_widths[c]) {
                    col_widths[c] = item_len;
                }
            }
            total_width += col_widths[c];
            if (c < current_cols - 1) {
                total_width += 1; // 1 space between columns
            }

            if (total_width > term_width) {
                valid = false;
                break;
            }
        }

        if (valid) {
            optimal_cols = current_cols;
            optimal_rows = rows;
            @memcpy(final_col_widths[0..current_cols], col_widths[0..current_cols]);
            break;
        }
    }

    if (optimal_cols == 1) {
        optimal_rows = total_items;
        final_col_widths[0] = files.maxDisplayLen() + (if (mode_opt.pure) 2 else 4);
    }

    for (0..optimal_rows) |r| {
        for (0..optimal_cols) |c| {
            const idx = c * optimal_rows + r;
            if (idx >= total_items) continue;

            const val = entries[idx];
            const item_len = if (mode_opt.pure) val.name.len + 2 else val.name.len + 4;

            // Print prefix, icon and name
            if (!mode_opt.pure) {
                const icon = getIcon(val.flags.is_dir, val.flags.is_symlink, val.flags.is_symlink_to_dir, val.name, config);
                try term.writer.print("  ", .{});

                try term.setColor(getColor(val.flags.is_dir, val.flags.is_symlink, val.flags.is_symlink_to_dir, val.name, config));
                try term.writer.print("{s}{s}", .{ icon, val.name });
                try term.setColor(Terminal.Color.reset);
            } else {
                try term.writer.print("  {s}", .{val.name});
            }

            // Print padding
            if (c < optimal_cols - 1) {
                const padding = final_col_widths[c] - item_len + 1; // +1 for inter-column space
                for (0..padding) |_| {
                    try term.writer.print(" ", .{});
                }
            }
        }
        try term.writer.print("\n", .{});
    }
}

/// One name per line, in the current sort order. No grid padding.
pub fn listOneline(
    files: zlist.Files,
    term: Terminal,
    comptime mode_opt: ModeOptionsComptime,
    config: cfg.Config,
) !void {
    for (files.liteEntries()) |val| {
        if (!mode_opt.pure) {
            const icon = getIcon(val.flags.is_dir, val.flags.is_symlink, val.flags.is_symlink_to_dir, val.name, config);
            try term.setColor(getColor(val.flags.is_dir, val.flags.is_symlink, val.flags.is_symlink_to_dir, val.name, config));
            try term.writer.print("{s}{s}", .{ icon, val.name });
            try term.setColor(Terminal.Color.reset);
        } else {
            try term.writer.print("{s}", .{val.name});
        }
        try term.writer.print("\n", .{});
    }
}

const DetailWidths = struct {
    git_len: usize,
    user_len: usize,
    group_len: usize,
    size_len: usize = 4,
    // "09 Jul 18:21" and "09 Jul  2025" are always 12 bytes wide.
    time_len: usize = 12,

    fn init(view_opt: LongViewOptions) DetailWidths {
        return .{
            .git_len = if (view_opt.header) 3 else 1,
            .user_len = if (view_opt.header) 4 else 0,
            .group_len = if (view_opt.header) 5 else 0,
        };
    }

    fn update(self: *DetailWidths, val: zlist.File, view_opt: LongViewOptions) !void {
        var size_buf: [32]u8 = undefined;
        if (view_opt.show_user) self.user_len = @max(self.user_len, val.username.len);
        if (view_opt.show_group) self.group_len = @max(self.group_len, val.groupname.len);
        if (view_opt.show_size) self.size_len = @max(self.size_len, (try val.humanSize(&size_buf)).len);
    }
};

fn printDetailHeader(
    term: Terminal,
    view_opt: LongViewOptions,
    show_git: bool,
    widths: DetailWidths,
) !void {
    if (show_git) try term.writer.print("Git ", .{});
    if (view_opt.show_permissions) try term.writer.print("Permissions ", .{});
    if (view_opt.show_user) try term.writer.print("{s:<[1]} ", .{ "User", widths.user_len });
    if (view_opt.show_group) try term.writer.print("{s:<[1]} ", .{ "Group", widths.group_len });
    if (view_opt.show_size) try term.writer.print("{s:>[1]} ", .{ "Size", widths.size_len });
    if (view_opt.show_time) try term.writer.print("{s:<[1]} ", .{ "Time", widths.time_len });
    try term.writer.print("Name\n", .{});
}

/// Print the leading metadata columns (git, perms, owner, size, time) for one long-view row.
fn printDetailColumns(
    term: Terminal,
    val: zlist.File,
    git_status: ?zlist.GitStatus,
    show_git: bool,
    comptime mode_opt: ModeOptionsComptime,
    view_opt: LongViewOptions,
    widths: DetailWidths,
    time_ctx: zlist.File.TimeContext,
    config: cfg.Config,
) !void {
    var perm_buf: [10]u8 = undefined;
    var size_buf: [32]u8 = undefined;
    var time_buf: [32]u8 = undefined;

    if (!mode_opt.pure) {
        try term.setColor(getColor(val.is_dir, val.is_symlink, val.is_symlink_to_dir, val.name, config));
    }

    if (show_git) {
        const git_char = getGitStatusChar(git_status) orelse ' ';
        const git_color = getGitStatusColor(git_status);
        try term.setColor(git_color);
        try term.writer.print("{c:>[1]} ", .{ git_char, widths.git_len });
    }

    if (view_opt.show_permissions) try term.writer.print("{s:<11} ", .{val.getPermissions(&perm_buf)});
    if (view_opt.show_user) try term.writer.print("{s:<[1]} ", .{ val.username, widths.user_len });
    if (view_opt.show_group) try term.writer.print("{s:<[1]} ", .{ val.groupname, widths.group_len });
    if (view_opt.show_size) try term.writer.print("{s:>[1]} ", .{ try val.humanSize(&size_buf), widths.size_len });
    if (view_opt.show_time) try term.writer.print("{s:>[1]} ", .{ try val.formatTimeWithContext(time_ctx, &time_buf), widths.time_len });
}

/// list files in detail mode
pub fn listDetail(
    files: zlist.Files,
    term: Terminal,
    comptime mode_opt: ModeOptionsComptime,
    view_opt: LongViewOptions,
    config: cfg.Config,
) !void {
    var display_name_buf: [std.fs.max_path_bytes]u8 = undefined;

    const show_git = files.hasGitStatus() and !mode_opt.pure;

    // Grab wall clock and timezone offset once instead of per entry.
    const time_ctx: zlist.File.TimeContext = if (view_opt.show_time) .current() else undefined;

    var widths = DetailWidths.init(view_opt);
    if (view_opt.show_user or view_opt.show_group or view_opt.show_size) {
        for (0..files.len()) |i| {
            try widths.update(files.get(i), view_opt);
        }
    }

    if (view_opt.header) {
        try printDetailHeader(term, view_opt, show_git, widths);
    }

    for (0..files.len()) |i| {
        const val = files.get(i);
        const git_status = if (show_git) files.gitStatus(val.name) else null;
        try printDetailColumns(term, val, git_status, show_git, mode_opt, view_opt, widths, time_ctx, config);
        if (view_opt.show_icon and !mode_opt.pure) try term.writer.print("{s}", .{getIcon(val.is_dir, val.is_symlink, val.is_symlink_to_dir, val.name, config)});
        try term.writer.print("{s}", .{try val.formatLongDisplayName(&display_name_buf)});

        if (!mode_opt.pure) {
            try term.setColor(Terminal.Color.reset);
        }
        try term.writer.print("\n", .{});
    }
}

const TreeEntry = struct {
    name: []const u8,
    is_dir: bool,
    is_symlink: bool,
    is_symlink_to_dir: bool,
};

const TreeNode = struct {
    entry: TreeEntry,
    children: []TreeNode = &.{},
};

/// True when active filters can leave traversal-only dirs that may need pruning.
inline fn hasEntryFilter(opt: zlist.FilesOptions) bool {
    return opt.matches != null or opt.size_range != null or opt.changed_within != null;
}

inline fn branchConnector(first: bool, root_display: RootDisplay, is_last: bool) []const u8 {
    if (first and root_display == .none) return "";
    return if (is_last) "└──" else "├──";
}

inline fn childPrefix(first: bool, root_display: RootDisplay, is_last: bool) []const u8 {
    if (first and root_display == .none) return " ";
    return if (is_last) "    " else "│   ";
}

/// Print the root line for a recursive tree (`.`, dir name, or nothing).
inline fn printTreeRoot(
    term: Terminal,
    root_dir: []const u8,
    root_display: RootDisplay,
    config: cfg.Config,
) !void {
    switch (root_display) {
        .dot => try term.writer.writeAll(".\n"),
        .name => {
            try term.setColor(getColor(true, false, false, root_dir, config));
            try term.writer.writeAll(getIcon(true, false, false, root_dir, config));
            try term.writer.writeAll(root_dir);
            try term.setColor(Terminal.Color.reset);
            try term.writer.writeByte('\n');
        },
        .none => {},
    }
}

/// Print one tree row: indent prefix, branch connector, and entry name.
fn printTreeEntry(
    term: Terminal,
    prefix: []const u8,
    connector: []const u8,
    entry: TreeEntry,
    comptime mode_opt: ModeOptionsComptime,
    config: cfg.Config,
) !void {
    if (!mode_opt.pure) {
        try term.setColor(Terminal.Color.bright_blue);
        try term.writer.writeAll(prefix);
        try term.writer.writeAll(connector);
        // Switch straight to the entry color; no reset needed in between.
        try term.setColor(getColor(entry.is_dir, entry.is_symlink, entry.is_symlink_to_dir, entry.name, config));
        try term.writer.writeByte(' ');
        try term.writer.writeAll(getIcon(entry.is_dir, entry.is_symlink, entry.is_symlink_to_dir, entry.name, config));
        try term.writer.writeAll(entry.name);
        try term.setColor(Terminal.Color.reset);
        try term.writer.writeByte('\n');
    } else {
        try term.writer.writeAll(prefix);
        try term.writer.writeAll(connector);
        try term.writer.writeByte(' ');
        try term.writer.writeAll(entry.name);
        try term.writer.writeByte('\n');
    }
}

/// List files recursively; returns whether any non-traversal entry matched.
pub fn listRecursive(
    root_dir: []const u8,
    files: *zlist.Files,
    term: Terminal,
    prefix: []const u8,
    first: bool,
    dir: std.Io.Dir,
    comptime mode_opt: ModeOptionsComptime,
    root_display: RootDisplay,
    config: cfg.Config,
) !bool {
    // Filtered trees need pruning before printing; unfiltered runs stream directly.
    if (first and hasEntryFilter(files.options())) {
        return listRecursiveFiltered(root_dir, files, term, dir, mode_opt, root_display, config);
    }

    if (first) {
        try printTreeRoot(term, root_dir, root_display, config);
    }

    var prefix_buf: std.ArrayList(u8) = .empty;
    defer prefix_buf.deinit(std.heap.c_allocator);
    try prefix_buf.appendSlice(std.heap.c_allocator, prefix);

    return listRecursiveStream(files, term, &prefix_buf, first, dir, mode_opt, root_display, config);
}

fn listRecursiveStream(
    files: *zlist.Files,
    term: Terminal,
    prefix_buf: *std.ArrayList(u8),
    first: bool,
    dir: std.Io.Dir,
    comptime mode_opt: ModeOptionsComptime,
    root_display: RootDisplay,
    config: cfg.Config,
) !bool {
    if (files.recursionLimitReached()) {
        return false;
    }

    const can_descend = files.canRecurseIntoChildren();
    const entries = files.liteEntries();
    const total = entries.len;
    var matched = false;

    // Reuse one arena across sibling subdirs at this depth.
    var sub_arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer sub_arena.deinit();

    for (entries, 0..) |val, i| {
        if (!val.flags.traversal_only) matched = true;
        const is_last = (i == total - 1);
        const connector = branchConnector(first, root_display, is_last);

        try printTreeEntry(term, prefix_buf.items, connector, .{
            .name = val.name,
            .is_dir = val.flags.is_dir,
            .is_symlink = val.flags.is_symlink,
            .is_symlink_to_dir = val.flags.is_symlink_to_dir,
        }, mode_opt, config);

        if (val.flags.is_dir and can_descend) {
            const sub_dir = dir.openDir(files.io, val.name, .{ .iterate = true }) catch |err| {
                // print error message and continue
                try term.writer.print("\x1b[31mzl: cannot open directory '{s}': {any}\x1b[0m\n", .{ val.name, err });
                continue;
            };
            defer sub_dir.close(files.io);
            defer _ = sub_arena.reset(.retain_capacity);

            var sub_files = zlist.Files.init(
                sub_arena.allocator(),
                files.io,
                sub_dir,
                files.options(),
            ) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                else => {
                    try term.writer.print("\x1b[31mzl: cannot read directory '{s}': {s}\x1b[0m\n", .{ val.name, @errorName(err) });
                    continue;
                },
            };
            sub_files.setRecursionLevel(files.nextRecursionLevel());

            // Extend indent for children, then restore it on return.
            const saved_len = prefix_buf.items.len;
            defer prefix_buf.items.len = saved_len;

            try prefix_buf.appendSlice(std.heap.c_allocator, childPrefix(first, root_display, is_last));

            if (try listRecursiveStream(&sub_files, term, prefix_buf, false, sub_dir, mode_opt, root_display, config)) {
                matched = true;
            }

            // accumulate counts from subdirectories
            files.addReportTotals(sub_files);
        }
    }

    return matched;
}

/// Prune empty traversal-only branches before printing so connectors (`├──`/`└──`)
/// stay accurate and an empty result prints nothing.
fn listRecursiveFiltered(
    root_dir: []const u8,
    files: *zlist.Files,
    term: Terminal,
    dir: std.Io.Dir,
    comptime mode_opt: ModeOptionsComptime,
    root_display: RootDisplay,
    config: cfg.Config,
) !bool {
    var tree_arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer tree_arena.deinit();

    const nodes = try buildFilteredTree(tree_arena.allocator(), files, dir);
    if (nodes.len == 0) return false;

    try printTreeRoot(term, root_dir, root_display, config);

    var prefix_buf: std.ArrayList(u8) = .empty;
    defer prefix_buf.deinit(tree_arena.allocator());
    try printFilteredNodes(tree_arena.allocator(), term, nodes, &prefix_buf, true, mode_opt, root_display, config);
    return true;
}

/// Collect matching entries and only the traversal-only dirs that lead to them.
fn buildFilteredTree(
    tree_alloc: std.mem.Allocator,
    files: *zlist.Files,
    dir: std.Io.Dir,
) ![]TreeNode {
    if (files.recursionLimitReached()) return &.{};

    const can_descend = files.canRecurseIntoChildren();
    var kept: std.ArrayList(TreeNode) = .empty;

    // Reuse one arena across sibling subdirs; only surviving names are copied to tree_alloc.
    var sub_arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer sub_arena.deinit();

    for (files.liteEntries()) |val| {
        var children: []TreeNode = &.{};

        if (val.flags.is_dir and can_descend) {
            if (dir.openDir(files.io, val.name, .{ .iterate = true })) |sub_dir| {
                defer sub_dir.close(files.io);
                defer _ = sub_arena.reset(.retain_capacity);

                if (zlist.Files.init(
                    sub_arena.allocator(),
                    files.io,
                    sub_dir,
                    files.options(),
                )) |loaded| {
                    var sub_files = loaded;
                    sub_files.setRecursionLevel(files.nextRecursionLevel());

                    children = try buildFilteredTree(tree_alloc, &sub_files, sub_dir);
                    files.addReportTotals(sub_files);
                } else |err| switch (err) {
                    error.OutOfMemory => return error.OutOfMemory,
                    else => std.debug.print("zl: cannot read directory '{s}': {s}\n", .{ val.name, @errorName(err) }),
                }
            } else |err| {
                std.debug.print("zl: cannot open directory '{s}': {s}\n", .{ val.name, @errorName(err) });
            }
        }

        // Drop traversal-only dirs that ended up with no matching descendants.
        if (val.flags.traversal_only and children.len == 0) continue;

        try kept.append(tree_alloc, .{
            .entry = .{
                .name = try tree_alloc.dupe(u8, val.name),
                .is_dir = val.flags.is_dir,
                .is_symlink = val.flags.is_symlink,
                .is_symlink_to_dir = val.flags.is_symlink_to_dir,
            },
            .children = children,
        });
    }

    return kept.items;
}

/// Print an already-pruned tree, reusing `prefix_buf` across levels.
fn printFilteredNodes(
    alloc: std.mem.Allocator,
    term: Terminal,
    nodes: []const TreeNode,
    prefix_buf: *std.ArrayList(u8),
    first: bool,
    comptime mode_opt: ModeOptionsComptime,
    root_display: RootDisplay,
    config: cfg.Config,
) !void {
    for (nodes, 0..) |node, i| {
        const is_last = (i == nodes.len - 1);
        const connector = branchConnector(first, root_display, is_last);
        try printTreeEntry(term, prefix_buf.items, connector, node.entry, mode_opt, config);

        if (node.children.len > 0) {
            // Extend indent for children, then restore it on return.
            const saved_len = prefix_buf.items.len;
            defer prefix_buf.items.len = saved_len;

            try prefix_buf.appendSlice(alloc, childPrefix(first, root_display, is_last));
            try printFilteredNodes(alloc, term, node.children, prefix_buf, false, mode_opt, root_display, config);
        }
    }
}

const DetailTreeNode = struct {
    file: zlist.File,
    git_status: ?zlist.GitStatus = null,
    children: []DetailTreeNode = &.{},
};

/// List files recursively in eza-style long view (metadata columns + tree).
/// Returns whether any non-traversal entry matched.
pub fn listRecursiveDetail(
    root_dir: []const u8,
    files: *zlist.Files,
    term: Terminal,
    dir: std.Io.Dir,
    comptime mode_opt: ModeOptionsComptime,
    view_opt: LongViewOptions,
    root_display: RootDisplay,
    config: cfg.Config,
) !bool {
    var tree_arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer tree_arena.deinit();
    const tree_alloc = tree_arena.allocator();

    const show_git = files.hasGitStatus() and !mode_opt.pure;
    var widths = DetailWidths.init(view_opt);

    // Buffer the tree first so column widths align globally and empty filtered dirs get pruned.
    const nodes = try buildDetailTree(tree_alloc, files, files, dir, show_git, view_opt, &widths);
    if (nodes.len == 0) return false;

    const root_file: ?zlist.File = if (root_display != .none)
        try loadRootDetail(tree_alloc, files.io, dir, root_dir, root_display, view_opt)
    else
        null;
    if (root_file) |rf| {
        if (view_opt.show_user or view_opt.show_group or view_opt.show_size) {
            try widths.update(rf, view_opt);
        }
    }

    const time_ctx: zlist.File.TimeContext = if (view_opt.show_time) .current() else undefined;

    if (view_opt.header) {
        try printDetailHeader(term, view_opt, show_git, widths);
    }

    if (root_file) |rf| {
        try printDetailTreeRow(term, rf, null, "", "", show_git, mode_opt, view_opt, widths, time_ctx, config);
    }

    var prefix_buf: std.ArrayList(u8) = .empty;
    defer prefix_buf.deinit(tree_alloc);
    try printDetailNodes(
        tree_alloc,
        term,
        nodes,
        &prefix_buf,
        true,
        show_git,
        mode_opt,
        view_opt,
        root_display,
        widths,
        time_ctx,
        config,
    );
    return true;
}

/// Stat the root directory itself so it renders as the top row of a long tree.
fn loadRootDetail(
    alloc: std.mem.Allocator,
    io: std.Io,
    dir: std.Io.Dir,
    root_dir: []const u8,
    root_display: RootDisplay,
    view_opt: LongViewOptions,
) !zlist.File {
    const root_entry: std.Io.Dir.Entry = .{ .name = ".", .kind = .directory, .inode = 0 };
    var user_cache: std.AutoHashMap(std.c.uid_t, []const u8) = .empty;
    var group_cache: std.AutoHashMap(std.c.gid_t, []const u8) = .empty;

    var root_file = (try zlist.File.init(
        alloc,
        io,
        &root_entry,
        &dir,
        .{
            .load_stat = true,
            .load_owner = view_opt.show_user or view_opt.show_group,
            .show_hidden = true,
        },
        &user_cache,
        &group_cache,
    )).?;
    if (root_display == .name) root_file.name = root_dir;
    return root_file;
}

/// Copy strings owned by a temporary subdir arena into the tree arena.
fn dupeFile(alloc: std.mem.Allocator, val: zlist.File) !zlist.File {
    var copy = val;
    copy.name = try alloc.dupe(u8, val.name);
    if (val.symlink_target) |target| copy.symlink_target = try alloc.dupe(u8, target);
    if (val.username.len > 0) copy.username = try alloc.dupe(u8, val.username);
    if (val.groupname.len > 0) copy.groupname = try alloc.dupe(u8, val.groupname);
    return copy;
}

/// Collect surviving entries for a long tree and track the widest column values.
fn buildDetailTree(
    tree_alloc: std.mem.Allocator,
    root_files: *const zlist.Files,
    files: *zlist.Files,
    dir: std.Io.Dir,
    show_git: bool,
    view_opt: LongViewOptions,
    widths: *DetailWidths,
) ![]DetailTreeNode {
    if (files.recursionLimitReached()) return &.{};

    const can_descend = files.canRecurseIntoChildren();
    const track_widths = view_opt.show_user or view_opt.show_group or view_opt.show_size;
    // Reuse the root git map instead of spawning `git status` per subdir.
    var child_opt = files.options();
    child_opt.show_git = false;

    var kept: std.ArrayList(DetailTreeNode) = .empty;

    // Reuse one arena across sibling subdirs; surviving fields get copied to tree_alloc.
    var sub_arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer sub_arena.deinit();

    for (0..files.len()) |i| {
        const val = files.get(i);
        var children: []DetailTreeNode = &.{};

        if (val.is_dir and can_descend) {
            if (dir.openDir(files.io, val.name, .{ .iterate = true })) |sub_dir| {
                defer sub_dir.close(files.io);
                defer _ = sub_arena.reset(.retain_capacity);

                if (zlist.Files.init(sub_arena.allocator(), files.io, sub_dir, child_opt)) |loaded| {
                    var sub_files = loaded;
                    sub_files.setRecursionLevel(files.nextRecursionLevel());

                    children = try buildDetailTree(tree_alloc, root_files, &sub_files, sub_dir, show_git, view_opt, widths);
                    files.addReportTotals(sub_files);
                } else |err| switch (err) {
                    error.OutOfMemory => return error.OutOfMemory,
                    else => std.debug.print("zl: cannot read directory '{s}': {s}\n", .{ val.name, @errorName(err) }),
                }
            } else |err| {
                std.debug.print("zl: cannot open directory '{s}': {s}\n", .{ val.name, @errorName(err) });
            }
        }

        if (val.traversal_only and children.len == 0) continue;
        if (track_widths) try widths.update(val, view_opt);

        try kept.append(tree_alloc, .{
            .file = try dupeFile(tree_alloc, val),
            .git_status = if (show_git) root_files.gitStatus(val.name) else null,
            .children = children,
        });
    }

    return kept.items;
}

fn printDetailNodes(
    alloc: std.mem.Allocator,
    term: Terminal,
    nodes: []const DetailTreeNode,
    prefix_buf: *std.ArrayList(u8),
    first: bool,
    show_git: bool,
    comptime mode_opt: ModeOptionsComptime,
    view_opt: LongViewOptions,
    root_display: RootDisplay,
    widths: DetailWidths,
    time_ctx: zlist.File.TimeContext,
    config: cfg.Config,
) !void {
    for (nodes, 0..) |node, i| {
        const is_last = (i == nodes.len - 1);
        const connector = branchConnector(first, root_display, is_last);
        try printDetailTreeRow(
            term,
            node.file,
            node.git_status,
            prefix_buf.items,
            connector,
            show_git,
            mode_opt,
            view_opt,
            widths,
            time_ctx,
            config,
        );

        if (node.children.len > 0) {
            // Extend indent for children, then restore it on return.
            const saved_len = prefix_buf.items.len;
            defer prefix_buf.items.len = saved_len;

            try prefix_buf.appendSlice(alloc, childPrefix(first, root_display, is_last));
            try printDetailNodes(
                alloc,
                term,
                node.children,
                prefix_buf,
                false,
                show_git,
                mode_opt,
                view_opt,
                root_display,
                widths,
                time_ctx,
                config,
            );
        }
    }
}

/// Print one long tree row: metadata columns, branch connector, icon, and name.
fn printDetailTreeRow(
    term: Terminal,
    val: zlist.File,
    git_status: ?zlist.GitStatus,
    prefix: []const u8,
    connector: []const u8,
    show_git: bool,
    comptime mode_opt: ModeOptionsComptime,
    view_opt: LongViewOptions,
    widths: DetailWidths,
    time_ctx: zlist.File.TimeContext,
    config: cfg.Config,
) !void {
    var display_name_buf: [std.fs.max_path_bytes]u8 = undefined;

    try printDetailColumns(term, val, git_status, show_git, mode_opt, view_opt, widths, time_ctx, config);

    if (prefix.len > 0 or connector.len > 0) {
        if (!mode_opt.pure) try term.setColor(Terminal.Color.bright_blue);
        try term.writer.writeAll(prefix);
        try term.writer.writeAll(connector);
        if (!mode_opt.pure) {
            try term.setColor(getColor(val.is_dir, val.is_symlink, val.is_symlink_to_dir, val.name, config));
        }
        try term.writer.writeByte(' ');
    }

    if (view_opt.show_icon and !mode_opt.pure) {
        try term.writer.writeAll(getIcon(val.is_dir, val.is_symlink, val.is_symlink_to_dir, val.name, config));
    }
    try term.writer.writeAll(try val.formatLongDisplayName(&display_name_buf));

    if (!mode_opt.pure) try term.setColor(Terminal.Color.reset);
    try term.writer.writeByte('\n');
}

/// print report after listing.
/// it will not flush the writer, plz flush it by yourself after calling this function.
pub inline fn printReport(files: zlist.Files, writer: anytype) !void {
    try writer.print(
        "\n  Found {d} contents in directory.\n  Folders: {d}\n  Files: {d}\n",
        .{
            files.total_folders + files.total_files,
            files.total_folders,
            files.total_files,
        },
    );
}

/// get terminal info
pub inline fn getTerminal(io: std.Io, writer: anytype, f: std.Io.File, color_use: ColorUse) !Terminal {
    const no_color = if (color_use == .never)
        true
    else if (color_use == .always)
        false
    else if (std.c.getenv("NO_COLOR")) |val|
        !std.mem.eql(u8, std.mem.span(val), "0")
    else
        false;

    const force_color = if (color_use == .always)
        true
    else if (color_use == .never)
        false
    else if (std.c.getenv("CLICOLOR_FORCE")) |val|
        !std.mem.eql(u8, std.mem.span(val), "0")
    else
        false;

    const term_mode = try Terminal.Mode.detect(io, f, no_color, force_color);
    return Terminal{
        .mode = term_mode,
        .writer = writer,
        .style = .reset,
    };
}

/// get terminal width
inline fn getTerminalWidth(handle: std.Io.File.Handle) usize {
    var winsize = std.mem.zeroes(std.posix.winsize);
    if (std.c.ioctl(handle, std.c.T.IOCGWINSZ, @intFromPtr(&winsize)) == 0) {
        return winsize.col;
    }

    // default width
    return 80;
}

inline fn getIcon(is_dir: bool, is_symlink: bool, is_symlink_to_dir: bool, name: []const u8, config: cfg.Config) []const u8 {
    if (is_dir) return config.dir_icon;

    if (is_symlink) {
        if (is_symlink_to_dir) {
            if (config.inherit_dir_symlink) return config.dir_icon;
            if (config.dir_symlink_icon) |icon| return icon;
            return " ";
        }
        if (!config.inherit_symlink) {
            if (config.symlink_icon) |icon| return icon;
            return " ";
        }
    }

    const ext = std.fs.path.extension(name);
    for (config.icon_by_ext) |entry| {
        if (std.mem.eql(u8, entry.ext, ext)) return entry.icon;
    }
    // `.file` in the zon, if present, replaces the built-in map.
    if (config.file_icon) |icon| return icon;
    if (icon_inventory.get(ext)) |icon| return icon;
    return " ";
}

inline fn getColor(is_dir: bool, is_symlink: bool, is_symlink_to_dir: bool, name: []const u8, config: cfg.Config) Terminal.Color {
    if (is_dir) return config.dir_color;

    if (is_symlink) {
        if (is_symlink_to_dir) {
            if (config.inherit_dir_symlink) return config.dir_color;
            if (config.dir_symlink_color) |color| return color;
            return .bright_cyan;
        }
        if (!config.inherit_symlink) {
            if (config.symlink_color) |color| return color;
            return .bright_cyan;
        }
    }

    const ext = std.fs.path.extension(name);
    for (config.color_by_ext) |entry| {
        if (std.mem.eql(u8, entry.ext, ext)) return entry.color;
    }
    if (config.file_color) |color| return color;
    if (color_inventory.get(ext)) |color| return color;
    return .bright_yellow;
}

inline fn getGitStatusChar(status: ?zlist.GitStatus) ?u8 {
    return switch (status orelse return null) {
        .modified => 'M',
        .added => 'A',
        .deleted => 'D',
        .renamed => 'R',
        .untracked => '?',
        .unmerged => 'U',
        .none => null,
    };
}

inline fn getGitStatusColor(status: ?zlist.GitStatus) Terminal.Color {
    return switch (status orelse return Terminal.Color.reset) {
        .modified => Terminal.Color.bright_yellow,
        .added => Terminal.Color.bright_green,
        .deleted => Terminal.Color.bright_red,
        .renamed => Terminal.Color.bright_blue,
        .untracked => Terminal.Color.bright_black,
        .unmerged => Terminal.Color.bright_red,
        .none => Terminal.Color.reset,
    };
}

test "oneline prints one name per line" {
    const io = std.testing.io;

    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();

    try tmp_dir.dir.writeFile(io, .{ .sub_path = "b.txt", .data = "b" });
    try tmp_dir.dir.writeFile(io, .{ .sub_path = "a.txt", .data = "a" });

    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var files = try zlist.Files.init(arena.allocator(), io, tmp_dir.dir, .{});
    defer files.deinit();

    var output_buf: [256]u8 = undefined;
    var output_writer: std.Io.Writer = .fixed(&output_buf);
    const term = Terminal{ .writer = &output_writer, .mode = .no_color, .style = .reset };

    try listOneline(files, term, .{ .pure = true }, .{});

    try std.testing.expectEqualStrings("a.txt\nb.txt\n", output_writer.buffered());
}

test "detail size column expands to fit its widest value" {
    const io = std.testing.io;

    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();

    var wide_data: [1004]u8 = undefined;
    @memset(&wide_data, 0);
    try tmp_dir.dir.writeFile(io, .{ .sub_path = "small.txt", .data = "123" });
    try tmp_dir.dir.writeFile(io, .{ .sub_path = "wide.txt", .data = &wide_data });

    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var files = try zlist.Files.init(
        arena.allocator(),
        io,
        tmp_dir.dir,
        .{ .show_detail = true },
    );
    defer files.deinit();

    var output_buf: [4096]u8 = undefined;
    var output_writer: std.Io.Writer = .fixed(&output_buf);
    const term = Terminal{ .writer = &output_writer, .mode = .no_color, .style = .reset };

    const view_opt = LongViewOptions{
        .show_permissions = false,
        .show_user = false,
        .show_group = false,
        .show_time = false,
        .show_icon = false,
    };
    try listDetail(files, term, .{ .pure = true }, view_opt, .{});

    try std.testing.expectEqualStrings(
        "   3B small.txt\n1004B wide.txt\n",
        output_writer.buffered(),
    );

    output_writer = .fixed(&output_buf);
    var header_view_opt = view_opt;
    header_view_opt.header = true;
    try listDetail(files, term, .{ .pure = true }, header_view_opt, .{});

    try std.testing.expectEqualStrings(
        " Size Name\n   3B small.txt\n1004B wide.txt\n",
        output_writer.buffered(),
    );
}

test "recursive" {
    const io = std.testing.io;

    var tmp_dir = std.testing.tmpDir(.{});
    defer tmp_dir.cleanup();
    try tmp_dir.dir.writeFile(io, .{ .sub_path = "test1.txt", .data = "hello 1" });
    try tmp_dir.dir.writeFile(io, .{ .sub_path = "test2.txt", .data = "hello 2" });

    try tmp_dir.dir.createDirPath(io, "sub_dir");
    var tmp_sub_dir = try tmp_dir.dir.openDir(io, "sub_dir", .{ .iterate = true });
    defer tmp_sub_dir.close(io);
    _ = try tmp_sub_dir.createFile(io, "sub_test1.txt", .{});

    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    // stdout
    var stdout_buf: [4096]u8 = undefined;
    const stdout_file = std.Io.File.stdout();
    var stdout_writer = stdout_file.writer(io, &stdout_buf);

    var files = try zlist.Files.init(
        allocator,
        io,
        tmp_dir.dir,
        .{},
    );
    defer files.deinit();

    const term = try getTerminal(io, &stdout_writer.interface, stdout_file, true, true);

    _ = try listRecursive(".", &files, term, "", true, tmp_dir.dir, .{ .pure = false }, .dot, .{});
    try stdout_writer.interface.flush();
}
