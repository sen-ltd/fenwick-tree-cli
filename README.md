# fenwick-tree-cli (`fen`)

A **Fenwick tree** (Binary Indexed Tree) on the command line — **Zig**, prefix
sums with point updates in `O(log n)` and `n` words of memory, plus an
`O(log n)` **find-by-rank** (select) via binary lifting. The whole structure
hangs on one bit trick: `i & -i`, the lowest set bit. No dependencies; a single
static binary.

```
$ echo "120 80 200 150 90 300 250 60 180 140 220 100" | \
    fen p:3 r:4:6 k:600 u:2:500 p:3 k:600 sum
built Fenwick tree: n=12, total=1890
  prefix[1..3]   = 400            # cumulative sales, months 1..3
  range[4..6]    = 540            # sum of a window, O(log n)
  find rank 600    = index 5      # cumulative first reaches 600 at month 5
  update idx 2 += 500  (total now 2390)
  prefix[1..3]   = 900            # the point update is live
  find rank 600    = index 2      # ...so now 600 is reached by month 2
  sum            = 2390
```

The array comes from stdin; operations are arguments applied left to right, so
updates are visible to later queries:

```
p:I     prefix sum of [1..=I]
r:L:R   range sum of [L..=R]
u:I:D   add D to index I (D may be negative, e.g. u:3:-5)
k:K     find-by-rank: smallest index whose running total reaches K
sum     total of the whole array
```

## Run

```sh
zig build test          # run the unit tests
zig build               # build ./zig-out/bin/fen
echo "3 1 4 1 5 9 2 6" | zig build run -- p:5 u:3:10 p:5 sum
```

Zig cross-compiles from any host with no extra toolchain, so a static Linux
binary is one flag away — no Docker needed:

```sh
zig build -Doptimize=ReleaseFast -Dtarget=x86_64-linux-musl
```

Built and tested with Zig 0.16.

## The one idea: `i & -i`

Index `i` (1-based) is made responsible for a slice of the array whose length is
its **lowest set bit**, `i & -i`. Index 6 (`0b110`) covers 2 elements, index 8
(`0b1000`) covers 8, index 12 (`0b1100`) covers 4. That single fact gives you
everything:

```zig
pub fn lowbit(i: usize) usize {
    return i & (~i +% 1); // i & -i, with wrapping negation on unsigned
}
```

**Prefix sum** peels the lowest set bit off, jumping across those slices toward 0:

```zig
pub fn prefix(self: *const Fenwick, i: usize) i64 {
    var s: i64 = 0;
    var x = i;
    while (x > 0) : (x -= lowbit(x)) s += self.tree[x];
    return s;
}
```

**Point update** adds it back, walking toward n:

```zig
pub fn update(self: *Fenwick, i: usize, delta: i64) void {
    var x = i;
    while (x <= self.n) : (x += lowbit(x)) self.tree[x] += delta;
}
```

Each walk touches one node per set bit — `O(log n)`. `range(l, r)` is just
`prefix(r) - prefix(l-1)`, and `fromSlice` builds the whole tree in `O(n)` by
pushing each slot's partial sum to its parent instead of doing `n` updates.

## The bonus: find-by-rank in one descent

When the stored values are non-negative (a frequency table), the same tree
answers *"what is the smallest index whose running total reaches K?"* — a select
/ find-by-rank — in a single `O(log n)` descent by binary lifting over powers of
two, without a separate structure:

```zig
pub fn findByRank(self: *const Fenwick, k: i64) usize {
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
```

A randomized test cross-checks it against a linear scan after 200 interleaved
updates (`findByRank after updates stays consistent with a linear scan`).

```
src/fenwick.zig — the tree: lowbit, prefix, update, range, findByRank (7 tests)
src/main.zig    — CLI: array on stdin, ops (p/r/u/k/sum) as arguments
```

## License

MIT

<!-- sen-publish:links -->
## Links

- 📝 記事: https://qiita.com/sen-ltd/items/9ca5681927b6395143a5
- 📝 dev.to: https://dev.to/sendotltd/building-a-fenwick-tree-bit-cli-in-zig-it-all-hangs-on-i-i-olog-n-prefix-sums-point-1bmm
<!-- /sen-publish:links -->
