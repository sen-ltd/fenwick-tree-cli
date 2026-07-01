//! fen — a Fenwick tree (Binary Indexed Tree) on the command line.
//!
//! The initial array is read from stdin as whitespace-separated integers.
//! Operations are given as arguments and applied left to right, so updates are
//! visible to later queries:
//!
//!   p:I       prefix sum of [1..=I]
//!   r:L:R     range sum of [L..=R]
//!   u:I:D     add D to index I (D may be negative, e.g. u:3:-5)
//!   k:K       find-by-rank: smallest index whose running total reaches K
//!   sum       total of the whole array
//!
//!   $ echo "3 1 4 1 5 9 2 6" | fen p:5 u:3:10 p:5 k:20 sum

const std = @import("std");
const fenwick = @import("fenwick.zig");

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const io = init.io;

    // Collect operation arguments.
    var ops: std.ArrayList([]const u8) = .empty;
    defer ops.deinit(gpa);
    var argv = std.process.Args.Iterator.init(init.minimal.args);
    _ = argv.skip();
    while (argv.next()) |a| try ops.append(gpa, a);

    // Read the array from stdin.
    const input = try readAllStdin(gpa);
    defer gpa.free(input);

    var vals: std.ArrayList(i64) = .empty;
    defer vals.deinit(gpa);
    var toks = std.mem.tokenizeAny(u8, input, " \t\r\n,");
    while (toks.next()) |t| {
        const v = std.fmt.parseInt(i64, t, 10) catch {
            return fail(io, "input contains a non-integer token: '{s}'", .{t});
        };
        try vals.append(gpa, v);
    }

    var tree = try fenwick.Fenwick.fromSlice(gpa, vals.items);
    defer tree.deinit();
    const n = tree.n;

    // Accumulate output, then write once.
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(gpa);

    try emit(&out, gpa, "built Fenwick tree: n={d}, total={d}\n", .{ n, tree.prefix(n) });

    for (ops.items) |op| {
        var parts = std.mem.splitScalar(u8, op, ':');
        const cmd = parts.next() orelse continue;

        if (std.mem.eql(u8, cmd, "sum")) {
            try emit(&out, gpa, "  sum            = {d}\n", .{tree.prefix(n)});
        } else if (std.mem.eql(u8, cmd, "p")) {
            const i = parseIdx(parts.next(), n) orelse return fail(io, "bad index in '{s}' (want 1..{d})", .{ op, n });
            try emit(&out, gpa, "  prefix[1..{d}]   = {d}\n", .{ i, tree.prefix(i) });
        } else if (std.mem.eql(u8, cmd, "r")) {
            const l = parseIdx(parts.next(), n) orelse return fail(io, "bad L in '{s}'", .{op});
            const r = parseIdx(parts.next(), n) orelse return fail(io, "bad R in '{s}'", .{op});
            if (l > r) return fail(io, "range needs L<=R in '{s}'", .{op});
            try emit(&out, gpa, "  range[{d}..{d}]    = {d}\n", .{ l, r, tree.range(l, r) });
        } else if (std.mem.eql(u8, cmd, "u")) {
            const i = parseIdx(parts.next(), n) orelse return fail(io, "bad index in '{s}'", .{op});
            const d = parseVal(parts.next()) orelse return fail(io, "bad delta in '{s}'", .{op});
            tree.update(i, d);
            try emit(&out, gpa, "  update idx {d} += {d}  (total now {d})\n", .{ i, d, tree.prefix(n) });
        } else if (std.mem.eql(u8, cmd, "k")) {
            const k = parseVal(parts.next()) orelse return fail(io, "bad k in '{s}'", .{op});
            const idx = tree.findByRank(k);
            if (idx > n) {
                try emit(&out, gpa, "  find rank {d}    = (beyond total)\n", .{k});
            } else {
                try emit(&out, gpa, "  find rank {d}    = index {d}\n", .{ k, idx });
            }
        } else {
            return fail(io, "unknown op '{s}' (use p:/r:/u:/k:/sum)", .{op});
        }
    }

    try std.Io.File.stdout().writeStreamingAll(io, out.items);
}

fn emit(out: *std.ArrayList(u8), gpa: std.mem.Allocator, comptime fmt: []const u8, args: anytype) !void {
    var buf: [256]u8 = undefined;
    const s = try std.fmt.bufPrint(&buf, fmt, args);
    try out.appendSlice(gpa, s);
}

fn readAllStdin(gpa: std.mem.Allocator) ![]u8 {
    var buf: std.ArrayList(u8) = .empty;
    errdefer buf.deinit(gpa);
    var tmp: [4096]u8 = undefined;
    while (true) {
        const nread = try std.posix.read(std.posix.STDIN_FILENO, &tmp);
        if (nread == 0) break;
        try buf.appendSlice(gpa, tmp[0..nread]);
    }
    return buf.toOwnedSlice(gpa);
}

fn parseIdx(tok: ?[]const u8, n: usize) ?usize {
    const t = tok orelse return null;
    const v = std.fmt.parseInt(usize, t, 10) catch return null;
    if (v < 1 or v > n) return null;
    return v;
}

fn parseVal(tok: ?[]const u8) ?i64 {
    const t = tok orelse return null;
    return std.fmt.parseInt(i64, t, 10) catch null;
}

fn fail(io: std.Io, comptime fmt: []const u8, args: anytype) !void {
    var buf: [256]u8 = undefined;
    const s = std.fmt.bufPrint(&buf, "error: " ++ fmt ++ "\n", args) catch "error\n";
    try std.Io.File.stderr().writeStreamingAll(io, s);
    return error.BadUsage;
}
