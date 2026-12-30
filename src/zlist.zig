//! Public API for zlist.
//!
//! Import this module with `@import("zlist")`.

const opts = @import("zlist/opts.zig");

/// Metadata for a single file or directory.
pub const File = @import("zlist/file.zig").File;
/// Lightweight hot fields for a single entry.
pub const FileLite = @import("zlist/file.zig").FileLite;
pub const FileFlags = @import("zlist/file.zig").FileFlags;
/// A collection of files returned by zlist.
pub const Files = @import("zlist/files.zig").Files;

pub const FilesOptions = opts.FilesOptions;
pub const FileOptions = opts.FileOptions;

pub const DirGrouping = opts.DirGrouping;
pub const SortType = opts.SortType;
pub const SizeRange = opts.SizeRange;
pub const GitStatus = @import("zlist/git.zig").GitStatus;

// Keep internal helpers in the test graph without exporting them.
test {
    _ = @import("zlist/name_pool.zig");
}
