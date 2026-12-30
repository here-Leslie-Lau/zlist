const std = @import("std");
const mem = std.mem;
const Terminal = std.Io.Terminal;
const builtin = @import("builtin");

const opts = @import("opts.zig");

const size_units = [_][]const u8{ "B", "K", "M", "G", "T" };
const month_names = [_][]const u8{ "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" };
/// ~6 months in seconds (6 * 30 days). Recent files show time; older files show year.
const six_months_secs: i64 = 180 * std.time.s_per_day;

/// Current wall-clock seconds since epoch. Windows falls back to 0 (stat is unsupported there).
inline fn wallSeconds() i64 {
    if (builtin.os.tag == .windows) return 0;
    var ts: std.c.timespec = undefined;
    if (std.c.clock_gettime(.REALTIME, &ts) != 0) return 0;
    return ts.sec;
}

/// POSIX `struct tm` layout shared by Darwin, glibc, musl, and BSDs.
const Tm = extern struct {
    tm_sec: c_int,
    tm_min: c_int,
    tm_hour: c_int,
    tm_mday: c_int,
    tm_mon: c_int,
    tm_year: c_int,
    tm_wday: c_int,
    tm_yday: c_int,
    tm_isdst: c_int,
    tm_gmtoff: c_long,
    tm_zone: ?[*:0]const u8,
};

extern "c" fn localtime_r(timer: *const std.c.time_t, result: *Tm) ?*Tm;

/// Local UTC offset in seconds (e.g. +28800 for UTC+8). Falls back to 0 on Windows or error.
inline fn localUtcOffsetSeconds(now_secs: i64) i64 {
    if (builtin.os.tag == .windows) return 0;
    const t: std.c.time_t = @intCast(now_secs);
    var tm: Tm = undefined;
    if (localtime_r(&t, &tm) == null) return 0;
    return @intCast(tm.tm_gmtoff);
}

// Date calculation algorithm developed by Neri/Schneider (2021): https://arxiv.org/abs/2102.06959v1
// Originally written in C++ version (https://github.com/cassioneri/calendar) of the
// mentioned paper.
// The Zig version is a port from the C++ version by FOberstein and can be
// found here: https://codeberg.org/FObersteiner/zdt/src/commit/e03e31e0754cd246428a2b83ff1ecfdc576e675e/benchmark/src/bmarks_zbench_calendar.zig#L100-L138

const Date = struct {
    year: i32 = 0,
    month: u32 = 0,
    day: u32 = 0,
};

const S: u32 = 82;
const K: u32 = 719468 + 146097 * S;
const L: u32 = 400 * S;

inline fn rdToDateCpp(N_U: i32) Date {
    // Rata die shift
    const N: u32 = @as(u32, @bitCast(N_U)) +% K;

    // Century
    const N_1: u32 = 4 * N + 3;
    const C: u32 = N_1 / 146097;
    const N_C: u32 = (N_1 % 146097) / 4;

    // Year
    const N_2: u32 = 4 * N_C + 3;
    const P_2: u64 = @as(u64, 2939745) * N_2;
    const Z: u32 = @intCast(P_2 / 4294967296);
    const N_Y: u32 = @intCast((P_2 % 4294967296) / 2939745 / 4);
    const Y: u32 = 100 * C + Z;

    // Month and day
    const N_3: u32 = 2141 * N_Y + 197913;
    const M: u32 = N_3 / 65536;
    const D: u32 = (N_3 % 65536) / 2141;

    // Map. (Notice the year correction, including type change.)
    const J: u32 = @intFromBool(N_Y >= 306);
    const Y_G: i32 = @intCast(@as(i32, @bitCast(Y -% L)) + @as(i32, @intCast(J)));
    const M_G: u32 = if (J != 0) M - 12 else M;
    const D_G: u32 = D + 1;

    return .{ .year = Y_G, .month = M_G, .day = D_G };
}

// Permission bits from posix standard
const S_IRUSR = 0o400;
const S_IWUSR = 0o200;
const S_IXUSR = 0o100;
const S_IRGRP = 0o040;
const S_IWGRP = 0o020;
const S_IXGRP = 0o010;
const S_IROTH = 0o004;
const S_IWOTH = 0o002;
const S_IXOTH = 0o001;
const S_ISUID = 0o4000;
const S_ISGID = 0o2000;
const S_ISVTX = 0o1000;

inline fn formatExecPermission(mode: u32, exec_bit: u16, special_bit: u16, special_char: u8, no_exec_special_char: u8) u8 {
    const has_exec = mode & exec_bit != 0;
    if (mode & special_bit != 0) {
        return if (has_exec) special_char else no_exec_special_char;
    }
    return if (has_exec) 'x' else '-';
}

pub const File = struct {
    const Self = @This();
    kind: std.Io.File.Kind,
    is_dir: bool,
    is_symlink: bool,
    is_symlink_to_dir: bool,
    is_exec: bool,
    is_hidden: bool,
    /// True when a dir missed a filter and was only kept so recursion can descend into it.
    traversal_only: bool = false,
    name: []const u8,

    stat_t: ?Stat,
    recursive_size: ?u64,
    symlink_target: ?[]const u8,
    username: []const u8,
    groupname: []const u8,

    /// Initialize a File from a directory entry.
    /// Return null if the file should be skipped (e.g., hidden files when not showing hidden).
    pub inline fn init(
        allocator: std.mem.Allocator,
        io: std.Io,
        entry: *const std.Io.Dir.Entry,
        dir: *const std.Io.Dir,
        opt: opts.FileOptions,
        username_inventory: *std.AutoHashMap(std.c.uid_t, []const u8),
        groupname_inventory: *std.AutoHashMap(std.c.gid_t, []const u8),
    ) !?Self {
        const is_dir: bool = (entry.kind == .directory);
        const is_symlink: bool = (entry.kind == .sym_link);
        const is_hidden: bool = (entry.name[0] == '.');
        var traversal_only = false;

        if (!opt.show_hidden and is_hidden) {
            return null;
        }
        if (opt.only_dir and !is_dir) {
            return null;
        }
        if (opt.only_file and is_dir) {
            return null;
        }
        if (!is_dir) {
            if (opt.exts) |exts| {
                if (shouldFilterByExt(entry.name, exts)) {
                    return null;
                }
            }
        }
        if (opt.matches) |matches| {
            if (!shouldIncludeByName(entry.name, matches)) {
                if (is_dir and opt.keep_dirs_for_match) {
                    traversal_only = true;
                } else {
                    return null;
                }
            }
        }

        // Only resolve symlink targets when directory grouping needs it.
        // Real directories already set is_dir; plain files never point to dirs.
        const is_symlink_to_dir = if (opt.resolve_symlink_dir and entry.kind == .sym_link) blk: {
            const stat = dir.statFile(io, entry.name, .{}) catch break :blk false;
            break :blk stat.kind == .directory;
        } else false;

        var file: Self = .{
            .kind = entry.kind,
            .is_hidden = is_hidden,
            .is_dir = is_dir,
            .is_symlink = is_symlink,
            .is_symlink_to_dir = is_symlink_to_dir,
            .is_exec = false,
            .traversal_only = traversal_only,
            .name = entry.name,
            .stat_t = null,
            .recursive_size = null,
            .symlink_target = null,
            .username = "",
            .groupname = "",
        };

        if (opt.load_stat) {
            const stat_res = file.getStatWithOwner(dir);
            file.stat_t = if (stat_res) |r| r.stat else null;

            if (isOutsideChangedWithin(file.stat_t, opt)) {
                if (is_dir and opt.keep_dirs_for_changed_within) {
                    file.traversal_only = true;
                } else {
                    return null;
                }
            }

            if (opt.size_range != null and is_dir) {
                if (opt.keep_dirs_for_size) {
                    file.traversal_only = true;
                } else {
                    return null;
                }
            } else if (shouldFilterBySize(file.stat_t, opt)) {
                return null;
            }

            if (opt.load_symlink_target and file.stat_t != null and file.stat_t.?.kind == .sym_link) {
                // read symlink target for symbolic links
                file.symlink_target = try file.readSymlinkTarget(allocator, io, dir);
            }

            if (opt.load_owner and builtin.os.tag != .windows) {
                if (stat_res) |r| {
                    file.username = lookupUserName(r.uid, allocator, username_inventory) orelse "UNKNOWN";
                    file.groupname = lookupGroupName(r.gid, allocator, groupname_inventory) orelse "UNKNOWN";
                } else {
                    file.username = "UNKNOWN";
                    file.groupname = "UNKNOWN";
                }
            }
        }

        return file;
    }

    inline fn shouldFilterByExt(name: []const u8, exts: []const []const u8) bool {
        const file_ext = std.fs.path.extension(name);
        const file_ext_no_dot = if (file_ext.len > 0) file_ext[1..] else "";

        for (exts) |ext| {
            const ext_no_dot = if (ext.len > 0 and ext[0] == '.') ext[1..] else ext;
            if (std.ascii.eqlIgnoreCase(file_ext_no_dot, ext_no_dot)) {
                return true;
            }
        }

        return false;
    }

    inline fn shouldIncludeByName(name: []const u8, matches: []const []const u8) bool {
        for (matches) |m| {
            // check if name contains m as a substring, ignoring case
            if (std.ascii.findIgnoreCase(name, m) != null) {
                return true;
            }
        }
        return false;
    }

    inline fn isOutsideChangedWithin(stat_t: ?Stat, opt: opts.FileOptions) bool {
        const max_age = opt.changed_within orelse return false;
        const stat = stat_t orelse return true;
        const now = opt.changed_within_now orelse return false;
        const age = stat.mtimeTimestamp().durationTo(now);
        return age.nanoseconds > max_age.nanoseconds;
    }

    inline fn shouldFilterBySize(stat_t: ?Stat, opt: opts.FileOptions) bool {
        const size_range = opt.size_range orelse return false;
        const stat = stat_t orelse return true;

        if (size_range.min_bytes) |min_bytes| {
            if (size_range.min_inclusive) {
                if (stat.size < min_bytes) {
                    return true;
                }
            } else if (stat.size <= min_bytes) {
                return true;
            }
        }

        if (size_range.max_bytes) |max_bytes| {
            if (size_range.max_inclusive) {
                if (stat.size > max_bytes) {
                    return true;
                }
            } else if (stat.size >= max_bytes) {
                return true;
            }
        }

        return false;
    }

    pub fn nameLessThan(_: void, lhs: Self, rhs: Self) bool {
        return std.ascii.orderIgnoreCase(lhs.name, rhs.name) == .lt;
    }

    pub fn nameLenLessThan(_: void, lhs: Self, rhs: Self) bool {
        return lhs.name.len < rhs.name.len;
    }

    pub fn dirMoreThan(_: void, lhs: Self, rhs: Self) bool {
        // directories first, then files
        if (lhs.is_dir != rhs.is_dir) {
            // true if lhs is dir and rhs is not
            return lhs.is_dir;
        }
        // otherwise, consider them equal for sorting
        return false;
    }

    pub fn mtimeMoreThan(_: void, lhs: Self, rhs: Self) bool {
        const a = lhs.stat_t orelse return false;
        const b = rhs.stat_t orelse return false;

        // Sort by modification time, newest first.
        if (a.mtime_sec != b.mtime_sec) return a.mtime_sec > b.mtime_sec;
        return a.mtime_nsec > b.mtime_nsec;
    }

    pub fn sizeMoreThan(_: void, lhs: Self, rhs: Self) bool {
        const lhs_size = lhs.effectiveSize() orelse return false;
        const rhs_size = rhs.effectiveSize() orelse return false;

        // sort by size, largest first
        return lhs_size > rhs_size;
    }

    /// get effective size for display and sorting.
    /// for directories, use recursive_size if available, otherwise fallback to stat size;
    /// for files, use stat size. Return null if no size information is available.
    pub inline fn effectiveSize(self: Self) ?u64 {
        if (self.is_dir) {
            if (self.recursive_size) |size| {
                return size;
            }
        }

        if (self.stat_t) |stat| {
            return stat.size;
        }

        return null;
    }

    /// Fall back to stat kind when readdir reports unknown.
    pub inline fn effectiveKind(self: Self) std.Io.File.Kind {
        if (self.kind != .unknown) return self.kind;
        if (self.stat_t) |stat| return stat.kind;
        return .unknown;
    }

    pub inline fn mtimeSeconds(self: Self) ?i64 {
        const stat = self.stat_t orelse return null;
        return stat.mtime_sec;
    }

    pub inline fn setRecursiveSize(self: *Self, size: u64) void {
        self.recursive_size = size;
    }

    pub inline fn statForName(name: []const u8, dir: *const std.Io.Dir) ?Stat {
        const temp_file = Self{
            .kind = .unknown,
            .is_dir = false,
            .is_symlink = false,
            .is_symlink_to_dir = false,
            .is_exec = false,
            .is_hidden = false,
            .name = name,
            .stat_t = null,
            .recursive_size = null,
            .symlink_target = null,
            .username = "",
            .groupname = "",
        };

        return temp_file.getStat(dir);
    }

    pub inline fn getStat(self: Self, dir: *const std.Io.Dir) ?Stat {
        const res = self.getStatWithOwner(dir) orelse return null;
        return res.stat;
    }

    inline fn getStatWithOwner(self: Self, dir: *const std.Io.Dir) ?StatWithOwner {
        switch (builtin.os.tag) {
            .windows => {
                // does not support
                return null;
            },
            .linux => {
                const linux = std.os.linux;

                // Ensure the path is null-terminated for the C API
                var name_z: [std.fs.max_path_bytes]u8 = undefined;
                @memcpy(name_z[0..self.name.len], self.name);
                name_z[self.name.len] = 0;

                var statx: linux.Statx = undefined;
                // Use dir.handle to perform fstatat/statx without opening the file
                const errno = linux.errno(linux.statx(dir.handle, @ptrCast(&name_z), linux.AT.SYMLINK_NOFOLLOW, linux.STATX.BASIC_STATS, &statx));

                switch (errno) {
                    .SUCCESS => {},
                    else => return null,
                }

                // convert statx mode to permissions and kind
                const m = statx.mode;
                const kind = switch (m & linux.S.IFMT) {
                    linux.S.IFDIR => std.Io.File.Kind.directory,
                    linux.S.IFLNK => std.Io.File.Kind.sym_link,
                    linux.S.IFSOCK => std.Io.File.Kind.unix_domain_socket,
                    linux.S.IFCHR => std.Io.File.Kind.character_device,
                    linux.S.IFBLK => std.Io.File.Kind.block_device,
                    linux.S.IFIFO => std.Io.File.Kind.named_pipe,
                    else => std.Io.File.Kind.file, // IFREG
                };

                // std.Io.File.Permissions representation (same as unix mode bits)
                const permissions: std.Io.File.Permissions = @fromBackingInt(@intCast(m & 0o7777));

                return .{
                    .stat = .{
                        .size = statx.size,
                        .kind = kind,
                        .permissions = permissions,
                        .mtime_sec = @intCast(statx.mtime.sec),
                        .mtime_nsec = @intCast(statx.mtime.nsec),
                    },
                    .uid = statx.uid,
                    .gid = statx.gid,
                };
            },
            else => {
                // posix-like (macOS, FreeBSD, etc)
                var buf: std.c.Stat = undefined;

                // Ensure the path is null-terminated for the C API
                var name_z: [std.fs.max_path_bytes]u8 = undefined;
                @memcpy(name_z[0..self.name.len], self.name);
                name_z[self.name.len] = 0;

                // Use std.c.fstatat to avoid opening the file, providing AT_SYMLINK_NOFOLLOW
                const result = std.c.fstatat(dir.handle, @ptrCast(&name_z), &buf, std.posix.AT.SYMLINK_NOFOLLOW);
                if (result != 0) {
                    return null;
                }

                const m = buf.mode;
                const kind = switch (m & std.posix.S.IFMT) {
                    std.posix.S.IFDIR => std.Io.File.Kind.directory,
                    std.posix.S.IFLNK => std.Io.File.Kind.sym_link,
                    std.posix.S.IFSOCK => std.Io.File.Kind.unix_domain_socket,
                    std.posix.S.IFCHR => std.Io.File.Kind.character_device,
                    std.posix.S.IFBLK => std.Io.File.Kind.block_device,
                    std.posix.S.IFIFO => std.Io.File.Kind.named_pipe,
                    else => std.Io.File.Kind.file,
                };

                const permissions: std.Io.File.Permissions = @fromBackingInt(@intCast(m & 0o7777));

                return .{
                    .stat = .{
                        .size = @intCast(buf.size),
                        .kind = kind,
                        .permissions = permissions,
                        .mtime_sec = @intCast(buf.mtimespec.sec),
                        .mtime_nsec = @intCast(buf.mtimespec.nsec),
                    },
                    .uid = buf.uid,
                    .gid = buf.gid,
                };
            },
        }

        return null;
    }

    pub inline fn getPermissions(self: Self, buf: *[10]u8) []const u8 {
        if (self.stat_t == null) {
            // unknown permissions
            @memset(buf, '-');
            return buf[0..10];
        }

        buf[0] = switch (self.stat_t.?.kind) {
            .directory => 'd',
            .sym_link => 'l',
            .unix_domain_socket => 's',
            .character_device => 'c',
            else => '-', // regular file
        };

        if (builtin.os.tag == .windows) {
            // TODO leslie: todo
        } else {
            // posix permissions
            const m = @backingInt(self.stat_t.?.permissions);
            // User
            buf[1] = if (m & S_IRUSR != 0) 'r' else '-';
            buf[2] = if (m & S_IWUSR != 0) 'w' else '-';
            buf[3] = formatExecPermission(m, S_IXUSR, S_ISUID, 's', 'S');
            // Group
            buf[4] = if (m & S_IRGRP != 0) 'r' else '-';
            buf[5] = if (m & S_IWGRP != 0) 'w' else '-';
            buf[6] = formatExecPermission(m, S_IXGRP, S_ISGID, 's', 'S');
            // Other
            buf[7] = if (m & S_IROTH != 0) 'r' else '-';
            buf[8] = if (m & S_IWOTH != 0) 'w' else '-';
            buf[9] = formatExecPermission(m, S_IXOTH, S_ISVTX, 't', 'T');
        }
        return buf;
    }

    pub inline fn formatLongDisplayName(self: Self, buf: []u8) ![]const u8 {
        if (self.symlink_target) |target| {
            return std.fmt.bufPrint(buf, "{s} -> {s}", .{ self.name, target });
        }

        return std.fmt.bufPrint(buf, "{s}", .{self.name});
    }

    inline fn lookupUserName(
        uid: std.c.uid_t,
        allocator: std.mem.Allocator,
        cache: *std.AutoHashMap(std.c.uid_t, []const u8),
    ) ?[]const u8 {
        if (cache.get(uid)) |str| return str;

        const name_opt: ?[]const u8 = if (std.c.getpwuid(uid)) |pw| std.mem.span(pw.name) else null;
        const owned = (if (name_opt) |n|
            allocator.dupe(u8, n)
        else
            std.fmt.allocPrint(allocator, "{d}", .{uid})) catch return null;

        cache.put(allocator, uid, owned) catch {
            allocator.free(owned);
            return null;
        };
        return owned;
    }

    inline fn lookupGroupName(
        gid: std.c.gid_t,
        allocator: std.mem.Allocator,
        cache: *std.AutoHashMap(std.c.gid_t, []const u8),
    ) ?[]const u8 {
        if (cache.get(gid)) |str| return str;

        const name_opt: ?[]const u8 = if (std.c.getgrgid(gid)) |gr| std.mem.span(gr.name) else null;
        const owned = (if (name_opt) |n|
            allocator.dupe(u8, n)
        else
            std.fmt.allocPrint(allocator, "{d}", .{gid})) catch return null;

        cache.put(allocator, gid, owned) catch {
            allocator.free(owned);
            return null;
        };
        return owned;
    }

    /// convert size in bytes to human-readable format
    pub inline fn humanSize(self: Self, buf: []u8) ![]u8 {
        const bytes = self.effectiveSize() orelse {
            return std.fmt.bufPrint(buf, "?B", .{});
        };
        if (bytes < 1024) {
            return std.fmt.bufPrint(buf, "{d}B", .{bytes});
        }

        // Pick the largest unit (K/M/G/T) that fits.
        var unit_idx: usize = 0;
        var unit_size: u64 = 1;
        while (unit_idx < size_units.len - 1 and bytes >= (unit_size << 10)) : (unit_idx += 1) {
            unit_size <<= 10;
        }

        // Round remainder to 1 decimal place without floats (+ unit_size/2 for half-up).
        var whole = bytes / unit_size;
        const rem = bytes % unit_size;
        var tenths = (rem * 10 + unit_size / 2) / unit_size;
        if (tenths == 10) {
            whole += 1;
            tenths = 0;
        }

        // Carry to next unit if rounding hit 1024 (e.g. 1023.95K -> 1.0M).
        if (whole >= 1024 and unit_idx < size_units.len - 1) {
            unit_idx += 1;
            whole = 1;
            tenths = 0;
        }

        return std.fmt.bufPrint(buf, "{d}.{d}{s}", .{ whole, tenths, size_units[unit_idx] });
    }

    /// Snapshot of current wall clock and local UTC offset, reused across a listing
    /// so formatting many files doesn't repeat `clock_gettime` and `localtime_r`.
    pub const TimeContext = struct {
        now_secs: i64,
        utc_offset_secs: i64,

        pub inline fn current() TimeContext {
            const now_secs = wallSeconds();
            return .{
                .now_secs = now_secs,
                .utc_offset_secs = localUtcOffsetSeconds(now_secs),
            };
        }
    };

    /// Format modification time for long view in local time.
    /// Within ~6 months: "09 Jul 18:21"; older: "09 Jul  2025".
    pub inline fn formatTime(self: Self, buf: []u8) ![]u8 {
        return self.formatTimeWithContext(.current(), buf);
    }

    /// Same as `formatTime`, but reuses a precomputed `TimeContext`.
    pub inline fn formatTimeWithContext(self: Self, ctx: TimeContext, buf: []u8) ![]u8 {
        const mtime_secs = self.stat_t.?.mtime_sec;

        // Shift UTC timestamp into local time before splitting into date and HH:MM.
        const local_secs: u64 = @intCast(@max(mtime_secs +| ctx.utc_offset_secs, 0));
        const epoch_day = local_secs / 86_400;
        const date = rdToDateCpp(@intCast(epoch_day));

        const day_leftover_sec = local_secs % 86_400;
        const hour = day_leftover_sec / 3600;
        const min = (day_leftover_sec % 3600) / 60;

        // Use raw UTC timestamps for the 6-month cutoff so timezone offset cancels out.
        if (ctx.now_secs - mtime_secs < six_months_secs) {
            return std.fmt.bufPrint(buf, "{d:0>2} {s} {d:0>2}:{d:0>2}", .{
                date.day,
                month_names[date.month - 1],
                hour,
                min,
            });
        }
        return std.fmt.bufPrint(buf, "{d:0>2} {s}  {d}", .{
            date.day,
            month_names[date.month - 1],
            date.year,
        });
    }

    inline fn readSymlinkTarget(self: Self, allocator: std.mem.Allocator, io: std.Io, dir: *const std.Io.Dir) !?[]const u8 {
        if (builtin.os.tag == .windows) {
            return null;
        }

        // i think 512 bytes should be enough (yet 0-0).
        var target_buf: [512]u8 = undefined;
        const len = dir.readLink(io, self.name, &target_buf) catch |err| switch (err) {
            error.NotLink, error.FileNotFound => return null,
            else => return err,
        };

        return try allocator.dupe(u8, target_buf[0..len]);
    }
};

/// Wrapper around std.Io.Dir.Stat to store only necessary fields for display.
/// Cross-platform.
const Stat = struct {
    size: u64,
    kind: std.Io.File.Kind,
    permissions: std.Io.File.Permissions,
    // Keep Stat 8-byte aligned instead of i96 Timestamp's 16-byte alignment.
    mtime_sec: i64,
    mtime_nsec: u32,

    inline fn mtimeTimestamp(self: Stat) std.Io.Timestamp {
        return .{
            .nanoseconds = @as(i96, self.mtime_sec) * std.time.ns_per_s + @as(i96, self.mtime_nsec),
        };
    }
};

// uid/gid are only needed during init to resolve owner names, so keep them out of File.
const StatWithOwner = struct {
    stat: Stat,
    uid: std.c.uid_t,
    gid: std.c.gid_t,
};

/// Packed hot flags so FileLite stays 24 bytes.
pub const FileFlags = bitpack struct(u8) {
    is_dir: bool = false,
    is_symlink: bool = false,
    is_symlink_to_dir: bool = false,
    is_hidden: bool = false,
    traversal_only: bool = false,
    // just reverse
    _pad: u3 = 0,
};

/// Hot entry fields.
pub const FileLite = struct {
    name: []const u8,
    kind: std.Io.File.Kind,
    flags: FileFlags = .{},

    /// Assemble a full File from hot fields and optional cold details.
    pub inline fn toFile(self: FileLite, detail: ?FileDetail) File {
        const d = detail orelse FileDetail{};
        return .{
            .kind = self.kind,
            .is_dir = self.flags.is_dir,
            .is_symlink = self.flags.is_symlink,
            .is_symlink_to_dir = self.flags.is_symlink_to_dir,
            .is_exec = false,
            .is_hidden = self.flags.is_hidden,
            .traversal_only = self.flags.traversal_only,
            .name = self.name,
            .stat_t = d.stat_t,
            .recursive_size = d.recursive_size,
            .symlink_target = d.symlink_target,
            .username = d.username,
            .groupname = d.groupname,
        };
    }

    pub inline fn fromFile(f: File) FileLite {
        return .{
            .name = f.name,
            .kind = f.kind,
            .flags = .{
                .is_dir = f.is_dir,
                .is_symlink = f.is_symlink,
                .is_symlink_to_dir = f.is_symlink_to_dir,
                .is_hidden = f.is_hidden,
                .traversal_only = f.traversal_only,
            },
        };
    }
};

/// Cold metadata allocated only when stat/detail info is needed.
pub const FileDetail = struct {
    stat_t: ?Stat = null,
    recursive_size: ?u64 = null,
    symlink_target: ?[]const u8 = null,
    username: []const u8 = "",
    groupname: []const u8 = "",

    pub inline fn fromFile(f: File) FileDetail {
        return .{
            .stat_t = f.stat_t,
            .recursive_size = f.recursive_size,
            .symlink_target = f.symlink_target,
            .username = f.username,
            .groupname = f.groupname,
        };
    }
};
