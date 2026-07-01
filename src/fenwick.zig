//! A Fenwick tree (a.k.a. Binary Indexed Tree): prefix sums with point updates,
//! both in O(log n), in n words of memory.
//!
//! The whole structure hangs on one bit trick. Index `i` (1-based) is made
//! responsible for a range of the array whose length is `i & -i` — the value of
//! its lowest set bit. So index 6 (0b110) covers 2 elements, index 8 (0b1000)
//! covers 8, index 12 (0b1100) covers 4. To sum a prefix `[1..i]` you peel off
//! the lowest set bit repeatedly, jumping across those ranges; to update a point
//! you add it back. Each walk visits one node per set bit, hence O(log n):
//!
//!   lowbit(i) = i & -i          // isolate the lowest set bit
//!   prefix(i): i -= lowbit(i)    // walk down toward 0
//!   update(i): i += lowbit(i)    // walk up toward n
//!
//! On top of that, when all stored values are non-negative (a frequency table),
//! the same tree answers "what is the smallest index whose running total reaches
//! k?" — a *select* / find-by-rank — in a single O(log n) descent by binary
//! lifting over the powers of two. See `findByRank`.

const std = @import("std");

/// The lowest set bit of `i` (i & -i), computed with wrapping negation because
/// the index is unsigned. Zero maps to zero.
pub fn lowbit(i: usize) usize {
    return i & (~i +% 1);
}

pub const Fenwick = struct {
    n: usize,
    tree: []i64, // 1-based; tree[0] is unused
    gpa: std.mem.Allocator,

    /// An all-zero tree over indices 1..=n.
    pub fn init(gpa: std.mem.Allocator, n: usize) !Fenwick {
        const tree = try gpa.alloc(i64, n + 1);
        @memset(tree, 0);
        return .{ .n = n, .tree = tree, .gpa = gpa };
    }

    pub fn deinit(self: *Fenwick) void {
        self.gpa.free(self.tree);
    }

    /// Build directly from initial values in O(n): seed each slot, then push its
    /// partial sum up to its parent (i + lowbit(i)). Cheaper than n updates.
    pub fn fromSlice(gpa: std.mem.Allocator, vals: []const i64) !Fenwick {
        var f = try init(gpa, vals.len);
        for (vals, 1..) |v, i| f.tree[i] = v;
        var i: usize = 1;
        while (i <= f.n) : (i += 1) {
            const j = i + lowbit(i);
            if (j <= f.n) f.tree[j] += f.tree[i];
        }
        return f;
    }

    /// Add `delta` to the element at 1-based index `i`, walking up toward n.
    pub fn update(self: *Fenwick, i: usize, delta: i64) void {
        std.debug.assert(i >= 1 and i <= self.n);
        var x = i;
        while (x <= self.n) : (x += lowbit(x)) self.tree[x] += delta;
    }

    /// Sum of the prefix [1..=i], walking down toward 0. `i == 0` yields 0.
    pub fn prefix(self: *const Fenwick, i: usize) i64 {
        std.debug.assert(i <= self.n);
        var s: i64 = 0;
        var x = i;
        while (x > 0) : (x -= lowbit(x)) s += self.tree[x];
        return s;
    }

    /// Sum of the inclusive range [l..=r].
    pub fn range(self: *const Fenwick, l: usize, r: usize) i64 {
        std.debug.assert(l >= 1 and l <= r and r <= self.n);
        return self.prefix(r) - self.prefix(l - 1);
    }

    /// The smallest index whose prefix sum is ≥ `k`, or `n + 1` if no prefix
    /// reaches `k`. Assumes non-negative stored values (a frequency table).
    /// A single O(log n) descent by binary lifting over powers of two.
    pub fn findByRank(self: *const Fenwick, k: i64) usize {
        if (k <= 0) return 1;
        var pos: usize = 0;
        var rem = k;
        var pw = floorPow2(self.n);
        while (pw > 0) : (pw >>= 1) {
            const next = pos + pw;
            if (next <= self.n and self.tree[next] < rem) {
                pos = next;
                rem -= self.tree[pos];
            }
        }
        return pos + 1;
    }
};

/// Largest power of two ≤ n (0 for n == 0).
fn floorPow2(n: usize) usize {
    var p: usize = 0;
    var q: usize = 1;
    while (q <= n) {
        p = q;
        if (q > n / 2) break; // avoid overflow on the next doubling
        q <<= 1;
    }
    return p;
}

// ---- tests ----

const testing = std.testing;

fn brutedPrefix(vals: []const i64, i: usize) i64 {
    var s: i64 = 0;
    for (vals[0..i]) |v| s += v;
    return s;
}

test "lowbit isolates the lowest set bit" {
    try testing.expectEqual(@as(usize, 2), lowbit(6)); // 0b110 -> 0b010
    try testing.expectEqual(@as(usize, 8), lowbit(8)); // 0b1000
    try testing.expectEqual(@as(usize, 4), lowbit(12)); // 0b1100 -> 0b100
    try testing.expectEqual(@as(usize, 1), lowbit(7)); // 0b111 -> 0b001
}

test "prefix sums match brute force" {
    const vals = [_]i64{ 3, 1, 4, 1, 5, 9, 2, 6 };
    var f = try Fenwick.fromSlice(testing.allocator, &vals);
    defer f.deinit();
    var i: usize = 0;
    while (i <= vals.len) : (i += 1) {
        try testing.expectEqual(brutedPrefix(&vals, i), f.prefix(i));
    }
}

test "range sums" {
    const vals = [_]i64{ 3, 1, 4, 1, 5, 9, 2, 6 };
    var f = try Fenwick.fromSlice(testing.allocator, &vals);
    defer f.deinit();
    try testing.expectEqual(@as(i64, 4 + 1 + 5), f.range(3, 5));
    try testing.expectEqual(@as(i64, 3), f.range(1, 1));
    try testing.expectEqual(@as(i64, 31), f.range(1, 8));
}

test "point update then requery" {
    const vals = [_]i64{ 3, 1, 4, 1, 5 };
    var f = try Fenwick.fromSlice(testing.allocator, &vals);
    defer f.deinit();
    try testing.expectEqual(@as(i64, 8), f.prefix(3));
    f.update(2, 10); // 1 -> 11
    try testing.expectEqual(@as(i64, 18), f.prefix(3));
    try testing.expectEqual(@as(i64, 11), f.range(2, 2));
}

test "empty and single element" {
    var e = try Fenwick.init(testing.allocator, 0);
    defer e.deinit();
    try testing.expectEqual(@as(i64, 0), e.prefix(0));

    const one = [_]i64{42};
    var f = try Fenwick.fromSlice(testing.allocator, &one);
    defer f.deinit();
    try testing.expectEqual(@as(i64, 42), f.prefix(1));
    try testing.expectEqual(@as(usize, 1), f.findByRank(42));
}

test "findByRank locates the cumulative bucket" {
    // Frequencies; cumulative: [2,2,5,5,9]. findByRank(k) = first index whose
    // running total is >= k.
    const freq = [_]i64{ 2, 0, 3, 0, 4 };
    var f = try Fenwick.fromSlice(testing.allocator, &freq);
    defer f.deinit();
    try testing.expectEqual(@as(usize, 1), f.findByRank(1)); // total 2 at idx1
    try testing.expectEqual(@as(usize, 1), f.findByRank(2));
    try testing.expectEqual(@as(usize, 3), f.findByRank(3)); // idx2 has 0, idx3 reaches 5
    try testing.expectEqual(@as(usize, 3), f.findByRank(5));
    try testing.expectEqual(@as(usize, 5), f.findByRank(6)); // idx5 reaches 9
    try testing.expectEqual(@as(usize, 5), f.findByRank(9));
    try testing.expectEqual(@as(usize, 6), f.findByRank(10)); // beyond total -> n+1
}

test "findByRank after updates stays consistent with a linear scan" {
    var f = try Fenwick.init(testing.allocator, 16);
    defer f.deinit();
    var freq = [_]i64{0} ** 17; // 1-based mirror
    var seed: u64 = 12345;
    var rnd = std.Random.DefaultPrng.init(seed);
    _ = &seed;
    var op: usize = 0;
    while (op < 200) : (op += 1) {
        const idx = rnd.random().intRangeAtMost(usize, 1, 16);
        const d = rnd.random().intRangeAtMost(i64, 1, 5);
        f.update(idx, d);
        freq[idx] += d;

        var total: i64 = 0;
        for (freq[1..17]) |v| total += v;
        const k = rnd.random().intRangeAtMost(i64, 1, total);
        // linear scan reference
        var run: i64 = 0;
        var want: usize = 17;
        var i: usize = 1;
        while (i <= 16) : (i += 1) {
            run += freq[i];
            if (run >= k) {
                want = i;
                break;
            }
        }
        try testing.expectEqual(want, f.findByRank(k));
    }
}
