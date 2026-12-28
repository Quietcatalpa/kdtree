# kdtree

[中文说明：README_zh.md](README_zh.md)

Exact nearest-neighbour, radius, box, pair, and dual-tree neighbor-count queries for MoonBit using a static sliding-midpoint k-d tree under L1, L2, and L∞ metrics, with optional periodic boundaries.

## Quick start for reviewers / 评审快速上手

1. Install [MoonBit](https://www.moonbitlang.com/download) and run `moon version --all`.
   Tested with `moonc v1.0.0-rc2` and `v1.0.0-rc3`.
   安装 MoonBit 后核对编译器版本，参赛要求为 `moonc v1.0.0-rc1` 或更高。
2. Clone the repository, enter its root and fetch the package index. 克隆仓库，进入根目录，获取包索引。

   ```text
   git clone https://github.com/Quietcatalpa/kdtree.git
   cd kdtree
   moon update
   ```

3. Run `bash examples/quickstart/run.sh` or `./examples/quickstart/run.ps1` in PowerShell.
   在 Bash 或 PowerShell 中运行对应脚本。

   ```text
   OK: output matches expected_output.txt
   ```

The example finds the three nearest pickup sites on a city grid. The request, input files, and
expected CLI output are described in the [bilingual request / 双语验收说明](examples/quickstart/REQUEST.md).

### Check a changed input

Move the query to the Museum, check zero distance, and verify tie ordering and the switch from Manhattan to Euclidean distance.

With MoonBit, Python 3.9+ and Node.js 22+ on PATH, run
`python scripts/review.py` from the repository root. No pip or npm dependencies
are needed. The [review script](scripts/review.py) checks formatting, warnings,
the exact fixture output and process exit codes. It builds the [in-memory
example](examples/browser/browser.mbt) for JS and runs [the additional
checks](scripts/review.mjs) against that build. Three PASS lines indicate success.
The regular MoonBit test suite is separate.

The CLI prints `error:` and exits with code 2 on invalid requests. Help and
successful requests exit with code 0.

## Install

From the root of your MoonBit project, add the module from [mooncakes](https://mooncakes.io/).
To start from scratch, run `moon new kd-demo` and enter the `kd-demo` directory first.

```bash
moon add Quietcatalpa/kdtree
```

In the package that uses the library, add the import to its `moon.pkg`. For the quick
start below, the package is `cmd/main`. Merge the import into the existing block if it
already has one.

```text
import {
  "Quietcatalpa/kdtree" @kdtree,
}

pkgtype(kind: "executable")
```

The import alias makes the package available as `@kdtree` in that package's `.mbt` files.

### Use a local checkout offline

With Moon `0.1.20261207`, declare the dependency in your project's `moon.mod` using the
version from the checkout, then list both projects in `moon.work` next to `moon.mod`.
When running offline, also list the already available `moonbitlang/x` module required
by this checkout. Use your actual paths in the example below.

```text
// moon.mod
name = "local/kd-demo"

import {
  "Quietcatalpa/kdtree@0.3.1",
}
```

```text
// moon.work
members = [
  ".",
  "/path/to/kdtree",
  "/path/to/kdtree/.mooncakes/moonbitlang/x",
]
```

Use the same `moon.pkg` import as above and run the examples with `--frozen`.

## Quick start

Replace `cmd/main/main.mbt` with this program. It finds the two nearest points using the
default Euclidean metric. The returned index is zero-based in input row order, and the
distance is measured in the units of the input coordinates.

```moonbit
fn main {
  try {
    let points = @kdtree.Points::from_rows([
      [116.40, 39.90],
      [117.20, 39.13],
      [114.51, 38.04],
      [121.47, 31.23],
    ])
    let tree = @kdtree.KdTree::new(points)
    for nb in tree.knn([116.0, 39.5], 2) {
      println("index \{nb.index}  distance \{nb.distance}")
    }
  } catch {
    error => println((error : Error))
  }
}
```

Run it from your project root.

```bash
moon run cmd/main
```

```text
index 0  distance 0.565685424949241
index 1  distance 1.25574678976297
```

The periodic and pair-count programs below use APIs introduced in `0.2.0`. To run either one,
keep the same `moon.pkg` and replace `cmd/main/main.mbt` with the new program.

## Contents

- [Quick start for reviewers / 评审快速上手](#quick-start-for-reviewers--评审快速上手)
- [Install](#install)
- [Quick start](#quick-start)
- [Feature overview](#feature-overview)
- [Command line](#command-line)
- [Periodic boundaries](#periodic-boundaries)
- [Count nearby pairs](#count-nearby-pairs)
- [Examples](#examples)
- [API reference](#api-reference)
- [How it works](#how-it-works)
- [Performance](#performance)
- [How it is verified](#how-it-is-verified)
- [Not in scope](#not-in-scope)
- [Known limitations](#known-limitations)
- [Related packages](#related-packages)
- [Development notes](#development-notes)
- [Third-party projects](#third-party-projects)
- [References](#references)
- [License](#license)

## Feature overview

> Status: all features below are implemented and tested (MoonBit Hackathon 2026, December round).

| Capability | Library API | CLI / Example | Notes |
|---|---|---|---|
| Tree construction | `Points::from_rows`, `KdTree::new` | `--leaf-size`, `--boxsize` | Iterative sliding-midpoint split; Cartesian or flat torus |
| Exact k-NN search | `knn`, `knn_many`, `knn_with_stats` | `--k`, `--query` / `--queries` | Deterministic tie-breaking by ascending index; optional exclusive `upper_bound` |
| Radius search & count | `within_radius`, `radius_many`, `count_within` | `--radius` | Inclusive boundary; `count_within` sums covered subtrees without allocation |
| Axis-aligned box search | `within_box`, `within_box_with_stats` | `--box LO:HI` | Closed box; supports seam-crossing `lo > hi` on periodic axes |
| All pairs within distance | `pairs_within`, `pairs_within_with_stats` | `--pairs R` | Sorted `(i, j)` with `i < j`; 64-bit work totals |
| Dual-tree pair counting | `count_neighbors`, `count_neighbors_many` | `examples/count_neighbors` | Scalar or unsorted/repeated radii in one traversal; 64-bit cumulative counts |
| Distance & metrics | `Metric::{Manhattan, Euclidean, Chebyshev}`, `KdTree::distance_to` | `--metric l1\|l2\|linf` | L2 uses power-of-two scaling at extreme magnitudes |
| Exhaustive reference | `brute_knn`, `brute_radius`, `brute_box` | — | Shares input validation with `KdTree` |
| Structured CLI output | `@cli.run`, `@cli.read_table` | `--json` | Outputs `mode`, `columns`, `point_count`, results, and `stats` |

## Command line

Unknown option names and flags supplied in place of values are rejected. A UTF-8 BOM on the points header is accepted. Quoted fields must close on the same line. Files must be UTF-8: Excel's plain "CSV" uses the system code page (GBK on Chinese Windows), and the CLI then asks for "CSV UTF-8 (Comma delimited)".

Single k-NN query on a CSV table:

```bash
moon run cmd/main -- --points examples/cities.csv --label city --query 121.5,37.5 --k 3 --metric l1
```

```text
3 nearest of 15 points (L1)
rank  label         distance
1     Yantai        0.09
2     Weihai        0.63
3     Dalian        1.52
```

Use `--queries FILE` to query multiple points in one run. The query CSV has one point per row
and no header. Put coordinates in the order selected by `--cols` (or in points-file column order
with the label column skipped). Blank lines are skipped, and result groups follow the query order.

```bash
moon run cmd/main -- --points examples/cities.csv --label city --queries examples/city_queries.csv --k 2 --metric l1
```

```text
query 1
2 nearest of 15 points (L1)
rank  label         distance
1     Yantai        0.09
2     Weihai        0.63

query 2
2 nearest of 15 points (L1)
rank  label         distance
1     Beijing       0
2     Tianjin       1.57
```

Use `--radius R` in place of `--k K` for a single or batch radius query. A zero radius finds
points at the exact query coordinates.

```bash
moon run cmd/main -- --points examples/cities.csv --label city --query 116.4,39.9 --radius 0
```

```text
1 of 15 points within 0 (L2)
Beijing       0
```

Choose one of `--query`, `--queries`, `--box`, or `--pairs`. The two point-query modes accept
either `--k` or `--radius`. A points CSV with only a header uses the selected column names and
dimensions and returns empty results. `--leaf-size N` tunes the tree, and `--boxsize L[,L...]`
enables periodic boundary conditions. Run with `--help` for full usage.

### JSON output

Add `--json` to any query command to print one JSON object. A single point query produces
one entry in `queries`. With `--queries FILE`, entries follow the CSV row order.

| Scope | Fields |
|---|---|
| All modes | `mode` is `nearest`, `radius`, `box` or `pairs`. `columns` lists coordinate names in query order. `point_count` is the number of input points. |
| Nearest | `metric` is `l1`, `l2` or `linf`. `k` is the requested neighbor count. Each entry in `queries` has `query`, `neighbors` and `stats`. |
| Radius | `metric` and `radius` specify the search. Each entry in `queries` has `query`, `neighbors` and `stats`. |
| Box | `lo` and `hi` are the closed box corners. The top-level `neighbors` array contains `index` and `label` for each match. `stats` reports the box traversal. |
| Pairs | `metric` and `radius` specify the search. Each entry in `pairs` has `indices`, `labels` and `distance`. The top-level `stats` sums the radius-search work across all input points. |

`query` is the coordinate array. Nearest and radius neighbors have `index`, `label` and
`distance`. Indices are zero-based in points-file row order, excluding the header and blank
lines. With no `--label`, labels are string representations of the indices. Nearest neighbors
are sorted by distance and then index. Radius and box neighbors are sorted by index, and
pair indices are sorted lexicographically with the smaller index first in each pair. Empty
result arrays are `[]`. Distances use the selected metric at full floating-point precision.
JSON represents an infinite radius or a distance that overflows `Double` as the string
`"Infinity"`.
For example, a query at `(0, 0)` returns this entry for the first input point at
`(1.5e308, 1.5e308)` when using the default L2 metric.

```json
{"index":0,"label":"0","distance":"Infinity"}
```

`stats.nodes_visited` counts nodes entered after pruning. `stats.distance_evals` counts point
distance calculations during the search. A subtree accepted in full contributes one node and
zero point distance calculations. Box searches always have zero distance evaluations.

```bash
moon run cmd/main -- --points examples/cities.csv --label city --query 121.5,37.5 --k 2 --metric l1 --json
```

```json
{"mode":"nearest","columns":["lon","lat"],"point_count":15,"metric":"l1","k":2,"queries":[{"query":[121.5,37.5],"neighbors":[{"index":6,"label":"Yantai","distance":0.0899999999999963},{"index":5,"label":"Weihai","distance":0.6300000000000026}],"stats":{"nodes_visited":1,"distance_evals":15}}]}
```

```bash
moon run cmd/main -- --json --points examples/cities.csv --label city --queries examples/city_queries.csv --radius 0.1
```

```json
{"mode":"radius","columns":["lon","lat"],"point_count":15,"metric":"l2","radius":0.1,"queries":[{"query":[121.5,37.5],"neighbors":[{"index":6,"label":"Yantai","distance":0.06403124237432574}],"stats":{"nodes_visited":1,"distance_evals":15}},{"query":[116.4,39.9],"neighbors":[{"index":0,"label":"Beijing","distance":0}],"stats":{"nodes_visited":1,"distance_evals":15}}]}
```

## Periodic boundaries

Pass `boxsize=@kdtree.BoxSize::Uniform(L)` or `boxsize=@kdtree.BoxSize::PerAxis(lengths)` to
`KdTree::new` to search on a flat torus, matching SciPy's `cKDTree(data, boxsize=...)`. All input points must
lie in `[0, L)` in each dimension. Query points may lie outside `[0, L)` and are wrapped
into `[0, L)` before measuring distances across seams. For `within_box`, corners satisfy
`0 <= lo < L` and `0 <= hi <= L`, and `lo[j] > hi[j]` selects the wrapped interval
`[lo[j], L) ∪ [0, hi[j]]`.

```moonbit
fn main {
  try {
    let points = @kdtree.Points::from_rows([[0.25, 0.25], [7.75, 0.25], [4.0, 4.0]])
    let tree = @kdtree.KdTree::new(points, boxsize=@kdtree.BoxSize::Uniform(8.0))
    for nb in tree.knn([15.875, 0.25], 2, metric=@kdtree.Metric::Manhattan) {
      println("index \{nb.index}  distance \{nb.distance}")
    }
    let ids = tree.within_box([7.5, 0.0], [0.5, 1.0])
    println("[\{ids.map(i => i.to_string()).join(", ")}]")
  } catch {
    error => println((error : Error))
  }
}
```

```text
index 1  distance 0.125
index 0  distance 0.375
[0, 1]
```

On the command line, `--boxsize` takes one length or one per coordinate column and wraps
queries automatically.

```bash
moon run cmd/main -- --points examples/cities.csv --label city --boxsize 360,180 --query 481.5,37.5 --k 3 --metric l1
```

```text
3 nearest of 15 points (L1)
rank  label         distance
1     Yantai        0.09
2     Weihai        0.63
3     Dalian        1.52
```

## Count nearby pairs

`count_neighbors` includes the radius boundary. A self-join includes `(i, i)` and counts both
`(i, j)` and `(j, i)` when distinct indices qualify. Duplicate coordinates contribute once per
index pair. `count_neighbors_many` accepts repeated or unsorted radii and returns `[]` for an
empty array of radii. Zero and positive infinity are valid radii. If either tree is empty, the
pair count is zero for each valid radius. Two nonempty trees must have the same dimension and
must both be Cartesian or share the same period lengths on each axis. Use `pairs_within` to
list the unique pairs `(i, j)` with `i < j` inside one tree.

This program counts site–stop pairs using the default Euclidean metric.

```moonbit
fn main {
  try {
    let sites = @kdtree.KdTree::new(
      @kdtree.Points::from_rows([[0.0, 0.0], [3.0, 4.0]]),
    )
    let stops = @kdtree.KdTree::new(
      @kdtree.Points::from_rows([[0.0, 0.0], [0.0, 4.0], [3.0, 4.0]]),
    )
    let radii : Array[Double] = [0.0, 3.0, 4.0, 5.0]
    println("Pairs within 4: \{sites.count_neighbors(stops, 4.0)}")
    let counts = sites.count_neighbors_many(stops, radii)
    let labels = radii.map(r => r.to_string()).join(", ")
    let values = counts.map(n => n.to_string()).join(", ")
    println("Cumulative counts at [\{labels}]: [\{values}]")
  } catch {
    error => println((error : Error))
  }
}
```

```text
Pairs within 4: 4
Cumulative counts at [0, 3, 4, 5]: [2, 3, 4, 6]
```

From a checkout of this repository, you can also run `moon run examples/count_neighbors`.

## Examples

### k-NN half-moon classification

`moon run examples/knn_classify` classifies 200 held-out points of two interleaved half-moons by a
majority vote of their k nearest training points:

```text
k = 1: accuracy 0.985  confusion [99, 1] [2, 98]
k = 5: accuracy 0.98  confusion [99, 1] [3, 97]
k = 15: accuracy 0.98  confusion [99, 1] [3, 97]
```

### DBSCAN clustering

Density-based clustering separates non-convex shapes (such as interleaved half-moons) from
background outliers without knowing the number of clusters in advance.
[`examples/dbscan`](examples/dbscan) reuses [`examples/moons`](examples/moons) to generate
300 seeded half-moon points, appends 20 deterministic ChaCha8 background points, builds a
`KdTree`, and fetches every point's `eps`-neighborhood in one `tree.radius_many` call. Core
points (`neighbors >= min_samples`) form clusters numbered in order of their first core-point
index, border points take their smallest-index core neighbor's cluster, and remaining points
are marked as noise (`-1`). DBSCAN lives solely in the example package while the core
library remains focused on spatial indexing.

```bash
moon run examples/dbscan
moon run examples/dbscan -- --eps 0.25 --min-samples 5 --csv
```

Run without `--csv` to print cluster sizes, noise count, and core-point count; pass `--csv`
to print `index,x,y,cluster` rows. Per-point labels are cross-checked against a deterministic
SciPy `cKDTree` reference in `tools/golden_dbscan.py`.

## API reference

| Call | Returns |
|---|---|
| `Points::from_rows(rows, empty_dim=0)` | validated point set with equal row lengths and finite coordinates, or a zero-dimensional (or `empty_dim`-dimensional) point set for `[]` |
| `Points::at(i, j)`, `Points::point(i)` | coordinate `(i, j)` or fresh vector for point `i` |
| `KdTree::new(points, leaf_size=16, boxsize?)` | the tree, with zero nodes for an empty point set; optional `boxsize` enables periodic boundaries |
| `BoxSize::{Uniform(L), PerAxis(lengths)}` | uniform or per-axis positive finite period lengths for `[0, L)` coordinates |
| `tree.node_count()`, `tree.depth()` | total nodes and deepest leaf level (0 for an empty tree) |
| `tree.distance_to(index, q, metric=Euclidean)` | distance from stored point `index` to `q` in the tree's Cartesian or periodic geometry |
| `tree.knn(q, k, metric=Euclidean, upper_bound=inf)` | up to `k` `Neighbor { index, distance }`, ordered by returned distance then index. A finite bound requires `distance < upper_bound`. The default infinite bound includes overflowing distances. Requires `k >= 1` |
| `tree.knn_many(queries, k, metric=Euclidean, upper_bound=inf)` | an array of `knn` results in query order |
| `tree.knn_with_stats(q, k, ...)` | the same plus `SearchStats { nodes_visited, distance_evals }` |
| `tree.within_radius(q, r, metric=Euclidean)` | indices with distance `<= r`, ascending. At `r = 0`, returns exact coordinate matches |
| `tree.within_radius_with_stats(q, r, ...)` | the same indices plus `SearchStats` |
| `tree.radius_many(queries, r, metric=Euclidean)` | an array of `within_radius` results in query order |
| `tree.within_box(lo, hi)` | indices inside the closed box, ascending; on periodic axes, `lo > hi` wraps across the seam |
| `tree.within_box_with_stats(lo, hi)` | the same indices plus `SearchStats` with `distance_evals = 0` |
| `tree.pairs_within(r, metric=Euclidean)` | all `(i, j)`, `i < j`, with distance `<= r`, sorted |
| `tree.pairs_within_with_stats(r, ...)` | the same pairs plus `PairSearchStats` with 64-bit `nodes_visited` and `distance_evals` totals |
| `tree.count_within(q, r, metric=Euclidean)` | number of points within `r` |
| `tree.count_neighbors(other, r, metric=Euclidean)` | `Int64` count of pairs `(i, j)` drawn from `tree` and `other` with distance `<= r` |
| `tree.count_neighbors_many(other, radii, metric=Euclidean)` | `Array[Int64]` of cumulative pair counts for `radii : Array[Double]`, in input order |
| `brute_knn`, `brute_radius`, `brute_box` | exhaustive reference versions of the queries |
| `Metric::{Manhattan, Euclidean, Chebyshev}` | L1, L2, L∞ |
| `metric.distance(a, b)` | distance between equal-length vectors, with L2 scaling at extreme magnitudes |

### Contracts and errors

`knn_many` and `radius_many` take `queries : Array[FixedArray[Double]]`, reuse the same query
parameters for every row, and return an empty array for an empty batch with valid parameters.
When storing a query literal in a variable, declare it as
`let queries : Array[FixedArray[Double]] = [[0.0, 0.0], [1.0, 1.0]]`. Point rows passed to
`Points::from_rows` use `Array[Array[Double]]`. Convert existing dynamic rows for querying
with `rows.map(row => FixedArray::from_array(row))`.

For an empty tree, use `[]` as the query point and as each box corner (or a vector of length
`empty_dim` when `empty_dim > 0`). Valid searches return empty results, and counts and search
statistics return zero. A query vector or box corner of the wrong length raises
`DimensionMismatch`. When `k` exceeds the point count, unbounded k-NN returns every point.
Overflowing distances are `inf` and tie by index. Bounds compare distances at `Double` precision.
A zero-radius query includes a point at the query coordinates and all its duplicates. Coordinates
`-0.0` and `0.0` compare equal.

Low-level coordinate helpers do not perform runtime bounds or length checks:
* `Points::at(i, j)` and `Points::point(i)` require `0 <= i < points.n` and `0 <= j < points.dim`.
* `Points::coords` is exposed for read inspection (`n * dim` row-major buffer); do not mutate it
  after building a `KdTree`, because cached node boxes and index permutations assume immutable
  point coordinates.
* `Metric::distance(a, b)` iterates over `0..<a.length()` and requires `a.length() == b.length()`.

Constructors and queries with input validation raise `KdError`. Use `try ... catch` to
report invalid input from `fn main`, or match the variants to handle each error separately.
For example, a one-coordinate query against a two-dimensional tree prints
`expected 2 coordinates, got 1`.

`KdError::NotFinite` reports `NaN` or either infinity in a point row (`point >= 0`), query
point, or box corner (`point == -1`).
`KdError::DimensionMismatch` reports a row, query, box-corner, `PerAxis` `boxsize`, or
paired-tree dimension mismatch (checked only when both trees are nonempty).
`KdError::BadArgument` covers `k < 1`, non-positive or `NaN` upper bounds, negative or `NaN`
radii, inverted boxes (Cartesian), non-positive or non-finite `boxsize`, out-of-range periodic
points or box corners, mismatched `boxsize` in `count_neighbors`, out-of-range point indices in
`distance_to`, negative `empty_dim`, and `leaf_size < 1`.

## How it works

* **Construction (sliding midpoint).** Each node is cut at the middle of the widest side of its
  points' bounding box. If that leaves one side empty, the cut slides to an extreme point so each
  child is smaller (Maneewongvatana and Mount 1999). An explicit stack builds nodes in preorder.
  Leaves hold at most `leaf_size` points unless all points in a leaf coincide.
* **Search.** Queries use an explicit stack. k-NN visits the nearer child first and skips subtrees
  whose bounding box is farther than the current k-th best candidate. L2 returns exact zero after
  one pass when all coordinate differences are zero. At ordinary scales it takes the square root
  of the sum of squares directly. Near the limits of squaring it scales the differences by a
  power of two and converts the norm back to the original scale. k-NN ordering and bounds use the
  resulting rounded distances.
* **k-NN candidates.** Two parallel arrays hold distances and indices. When
  `min(k, point_count) <= 32`, candidates stay sorted through binary search and
  insertion. Larger queries use the pair of arrays as a bounded binary max-heap
  with the worst `(distance, index)` at the root. Heap updates take `O(log min(k, n))`
  amortized time including array growth (`n = point_count`). Candidate storage is `O(min(k, point_count))`.
  Heap results are sorted once after traversal.
* **Range queries** also report a whole subtree at once when its box lies entirely inside the
  query region. `count_within` adds the size of each fully covered subtree directly and uses
  traversal-stack space without building an array of matches.
* **Pair counts** visit two trees together, using box-to-box minimum and maximum distances to
  discard whole node pairs or count them by the product of their sizes. For `m` sorted radii
  in `d` dimensions, the traversal and prefix sum take `O((B + P) (d + log(m + 1)) + m)` time,
  where `B` is the number of node pairs visited and `P` the number of point pairs tested.
  With weak pruning, `P` can reach the product of the point counts. Unsorted radii add a sort
  that takes `O(m log m)` time.
* **Periodic boundaries.** When `boxsize` is supplied, query points are wrapped modulo each
  period into `[0, L)`, while traversal specializes to circular bounding-box gaps (`min_gap`
  and `max_gap`) so subtrees are pruned or accepted across periodic seams. Non-periodic trees
  specialize to the Cartesian path with zero period checks inside the search loops.

The [earlier benchmark](https://github.com/Quietcatalpa/kdtree/blob/0c61b79370d1e9542cfa8b4c2f0f28358eb856c7/README.md) used seed 11 and reported 27.27 distance
evaluations per 2D query (about 27). The current reproducible sample uses a
different seed and averages 29.81. These are input-dependent counts, not
elapsed times or worst-case bounds.

The table shows mean work over 200 L2 queries with 20,000 points, `k = 5`, and `leaf_size = 16`.
Each dimension starts from the ChaCha8 seed `kdtree-query-work-stats-20261211` and samples
coordinates uniformly in `[-5, 5)`. Brute-force search computes 20,000 distances per query.

```bash
moon run examples/work_stats
```

| dimension | distances computed | nodes visited |
|---|---|---|
| 2 | 29.81 | 16.995 |
| 3 | 56.375 | 25.63 |
| 5 | 172.855 | 65.245 |
| 8 | 766.135 | 239.345 |

## Performance

### Comparison with SciPy cKDTree

Run `python tools/compare.py` with [the pinned dependencies](tools/requirements.txt)
and MoonBit dependencies cached. [Recorded output](tools/compare/results.csv).
Measured on the author's Windows laptop, Moon 0.1.20261207, Node 24.15.0,
release mode, NumPy 2.2.6 and SciPy 1.15.3. Both sides use the same synthetic
inputs (multiplicative generator, seed 20261212, multiplier 48271, modulus
2147483647). Times exclude input generation, startup and compilation. We use
one warmup and the median of three measurements, with single-threaded BLAS.

All columns are milliseconds. Build measures one tree. The remaining columns
measure one batch of 64 query points in Euclidean distance. k-NN and sorted
radius queries average ten batches per measurement. Count measures one
`count_neighbors` against a prebuilt tree of those same queries. The radius
is 0.05 in a unit cube. Both use leaf size 16, with SciPy's `balanced_tree` and
`compact_nodes` disabled. The runner checks the k=5 index sum and exact pair
count, and MoonBit verifies the total number of radius hits.

| n | d | Runtime | Build | k=1 | k=5 | Radius | Count |
|---:|---:|:---|---:|---:|---:|---:|---:|
| 10000 | 2 | SciPy | 1.1818 | 0.0948 | 0.1064 | 0.5424 | 0.9132 |
| 10000 | 2 | wasm-gc | 1.2866 | 0.1091 | 0.3415 | 0.5871 | 8.0682 |
| 10000 | 2 | JS | 2.3988 | 0.1072 | 0.1690 | 0.7429 | 4.6930 |
| 10000 | 3 | SciPy | 1.1438 | 0.1040 | 0.1374 | 0.1586 | 1.0154 |
| 10000 | 3 | wasm-gc | 1.6114 | 0.1902 | 0.3420 | 0.3628 | 4.8084 |
| 10000 | 3 | JS | 3.6500 | 0.1351 | 0.2363 | 0.2228 | 7.1760 |
| 10000 | 5 | SciPy | 1.1455 | 0.1767 | 0.2747 | 0.1109 | 1.8884 |
| 10000 | 5 | wasm-gc | 1.9058 | 0.6613 | 0.7789 | 0.2030 | 7.7650 |
| 10000 | 5 | JS | 3.6830 | 0.3497 | 0.7294 | 0.1487 | 15.9658 |
| 10000 | 8 | SciPy | 1.1657 | 0.5333 | 0.9569 | 0.1281 | 3.1729 |
| 10000 | 8 | wasm-gc | 2.6942 | 1.8981 | 3.7620 | 0.2303 | 11.7645 |
| 10000 | 8 | JS | 5.7343 | 1.5475 | 2.8273 | 0.2622 | 24.7814 |
| 100000 | 2 | SciPy | 13.9867 | 0.1156 | 0.1205 | 3.4719 | 7.5693 |
| 100000 | 2 | wasm-gc | 15.7906 | 0.1061 | 0.1419 | 3.9477 | 27.4153 |
| 100000 | 2 | JS | 32.3231 | 0.1630 | 0.1876 | 4.9540 | 46.7340 |
| 100000 | 3 | SciPy | 18.0962 | 0.1291 | 0.1771 | 0.5181 | 8.0006 |
| 100000 | 3 | wasm-gc | 23.8253 | 0.2036 | 0.2888 | 0.9234 | 32.9766 |
| 100000 | 3 | JS | 38.9897 | 0.1953 | 0.3303 | 0.8777 | 63.1766 |
| 100000 | 5 | SciPy | 17.6736 | 0.2650 | 0.4323 | 0.3789 | 23.7046 |
| 100000 | 5 | wasm-gc | 24.7635 | 0.6207 | 1.2846 | 0.3582 | 62.2599 |
| 100000 | 5 | JS | 56.3149 | 0.6079 | 1.2310 | 0.3450 | 127.3641 |
| 100000 | 8 | SciPy | 16.0820 | 1.0957 | 2.0034 | 0.1725 | 26.8942 |
| 100000 | 8 | wasm-gc | 36.4594 | 4.0409 | 8.6564 | 0.4317 | 113.5196 |
| 100000 | 8 | JS | 70.8003 | 3.7070 | 7.0619 | 0.3850 | 230.9091 |

SciPy was faster on all builds and cross-tree counts. At 100,000 points
the wasm-gc k=1 batch was competitive in two dimensions and slower in eight.
The following separate benchmarks compare with exhaustive search in MoonBit.

These release-mode measurements were rerun on Windows (Intel Core
i9-14900HX) with Moon `0.1.20261207` (`454d7df`, 2026-12-07). The `wasm-gc` target ran with the
matching `moonrun` and the `js` target ran with Node.js v24.15.0.

```bash
moon run --release --target wasm-gc examples/bench
moon run --release --target js examples/bench
```

The benchmark generates points and 64 query vectors with a fixed ChaCha8 seed. Each coordinate
is uniform in `[0, 1)`. Both methods use the same Euclidean queries, and the tree uses
`leaf_size = 16`. Build time averages five calls to `KdTree::new` after one warm-up build.
Point generation and conversion to `Points` are outside the timed region.

For each k, an untimed pass checks that `knn` and `brute_knn` return identical indices,
ordering, and distances. The tree then gets 64 more untimed passes. The mean query time is
the elapsed time from the `@bench` monotonic clock divided by the number of queries, with
256 timed passes for the tree and three for brute force. The `brute_knn` baseline scans and
sorts all points for each query and requires no build step.

### `wasm-gc`

| Points | Dimensions | k | KD-tree build (ms) | KD-tree query (µs) | Brute-force query (µs) | Query speedup |
|---:|---:|---:|---:|---:|---:|---:|
| 10,000 | 2 | 1 | 1.09 | 0.739 | 905.07 | 1,224× |
| 10,000 | 2 | 5 | 1.09 | 0.950 | 911.05 | 959× |
| 10,000 | 3 | 1 | 1.19 | 0.892 | 859.30 | 963× |
| 10,000 | 3 | 5 | 1.19 | 1.701 | 891.27 | 524× |
| 10,000 | 5 | 1 | 1.31 | 2.745 | 913.09 | 333× |
| 10,000 | 5 | 5 | 1.31 | 5.843 | 893.24 | 153× |
| 10,000 | 8 | 1 | 1.79 | 16.604 | 869.44 | 52× |
| 10,000 | 8 | 5 | 1.79 | 29.368 | 1181.48 | 40× |
| 100,000 | 2 | 1 | 16.96 | 2.064 | 19931.96 | 9,658× |
| 100,000 | 2 | 5 | 16.96 | 2.503 | 20456.48 | 8,173× |
| 100,000 | 3 | 1 | 25.37 | 3.103 | 20892.26 | 6,733× |
| 100,000 | 3 | 5 | 25.37 | 5.185 | 21325.02 | 4,113× |
| 100,000 | 5 | 1 | 26.64 | 8.703 | 20941.44 | 2,406× |
| 100,000 | 5 | 5 | 26.64 | 18.732 | 20991.53 | 1,121× |
| 100,000 | 8 | 1 | 40.95 | 65.702 | 21306.55 | 324× |
| 100,000 | 8 | 5 | 40.95 | 125.076 | 21119.53 | 169× |

### `js`

| Points | Dimensions | k | KD-tree build (ms) | KD-tree query (µs) | Brute-force query (µs) | Query speedup |
|---:|---:|---:|---:|---:|---:|---:|
| 10,000 | 2 | 1 | 1.83 | 0.954 | 950.68 | 997× |
| 10,000 | 2 | 5 | 1.83 | 1.280 | 973.98 | 761× |
| 10,000 | 3 | 1 | 1.96 | 1.195 | 941.23 | 787× |
| 10,000 | 3 | 5 | 1.96 | 2.217 | 925.86 | 418× |
| 10,000 | 5 | 1 | 2.50 | 3.631 | 980.58 | 270× |
| 10,000 | 5 | 5 | 2.50 | 7.396 | 937.48 | 127× |
| 10,000 | 8 | 1 | 3.49 | 18.941 | 943.90 | 50× |
| 10,000 | 8 | 5 | 3.49 | 49.890 | 1525.66 | 31× |
| 100,000 | 2 | 1 | 40.12 | 2.758 | 23538.07 | 8,534× |
| 100,000 | 2 | 5 | 40.12 | 3.611 | 23538.55 | 6,519× |
| 100,000 | 3 | 1 | 40.83 | 3.051 | 23574.23 | 7,728× |
| 100,000 | 3 | 5 | 40.83 | 4.955 | 23890.23 | 4,822× |
| 100,000 | 5 | 1 | 49.40 | 11.556 | 23931.82 | 2,071× |
| 100,000 | 5 | 5 | 49.40 | 21.408 | 24498.46 | 1,144× |
| 100,000 | 8 | 1 | 69.80 | 77.469 | 24486.60 | 316× |
| 100,000 | 8 | 5 | 69.80 | 172.746 | 24168.04 | 140× |

Across both targets, the tree queried about 418× to 9,658× faster than the library's
`brute_knn` in 2–3 dimensions and about 31× to 324× faster in 8 dimensions. The speedup drops
as the search ball around the query intersects more node boxes in higher dimensions,
so the tree prunes fewer subtrees.

### Bounded k-NN candidates

```bash
moon run --release --target wasm-gc examples/bench -- --knn-heap
moon run --release --target js examples/bench -- --knn-heap
```

The seeded cases reuse the original ChaCha8 seed `kdtree-benchmark-seed-20261211-1`
and its 64 queries with `n = 10000`, `dim = 2`, and `leaf_size = 16`.
The reverse single-leaf case stores `[[10000.0], [9999.0], ..., [1.0]]` and
queries `[0.0]` with `n = k = leaf_size = 10000`. Each mode checks the complete
ordered results against `brute_knn` outside timing. Run the same commands with
`--knn-heap-stats` to compare the two traversal counters on every query before timing.

Both release builds used the same benchmark code on Windows with an Intel Core i9-14900HX.
Moon and `moonrun` were `0.1.20261207 (454d7df, 2026-12-07)`. The JavaScript runtime
was Node.js v24.15.0. Each case uses 5 warm-up batches and 9 timed batches. Each batch
runs 131,072 queries for `k = 1` and `k = 5`, 2,048 for `k = 1024`, and 16 for the
reverse leaf. Tree construction, input generation, and comparisons run outside timing.
The 193 queries per target returned identical traversal counts in both versions.

| Target | Case | Before (µs/query) | After (µs/query) | Change |
|---|---|---:|---:|---:|
| `wasm-gc` | Seeded, k = 1 | 0.674 | 0.645 | -4.3% |
| `wasm-gc` | Seeded, k = 5 | 0.882 | 0.967 | +9.6% |
| `wasm-gc` | Seeded, k = 1024 | 265.893 | 277.039 | +4.2% |
| `wasm-gc` | Reverse single leaf | 17522.106 | 761.400 | 23.0× faster |
| `js` | Seeded, k = 1 | 0.973 | 0.894 | -8.2% |
| `js` | Seeded, k = 5 | 2.707 | 2.336 | -13.7% |
| `js` | Seeded, k = 1024 | 1712.724 | 319.815 | -81.3% |
| `js` | Reverse single leaf | 233701.306 | 911.162 | 256.5× faster |

<details>
<summary>Raw batch samples (µs/query)</summary>

```text
target,scenario,k,version,9 samples in measurement order
wasm-gc,seeded,1,before,0.6888694763183594,0.6972801208496093,0.6671524047851562,0.6542251586914062,0.6815818786621093,0.6848518371582031,0.6355911254882812,0.6744873046875,0.6515365600585937
wasm-gc,seeded,1,after,0.6442520141601563,0.65673828125,0.6595664978027345,0.6424049377441406,0.6665748596191406,0.6453887939453125,0.6526664733886719,0.6388641357421875,0.64210205078125
wasm-gc,seeded,5,before,0.8823699951171875,0.8486793518066407,0.8743972778320312,0.8700149536132813,0.8806808471679687,0.8984146118164062,0.9118743896484375,0.9675025939941406,1.718071746826172
wasm-gc,seeded,5,after,0.9725822448730468,0.971112060546875,0.9774475097656251,0.9670799255371094,0.9193199157714843,0.9226646423339844,0.9168411254882813,0.9054885864257812,1.694538879394531
wasm-gc,seeded,1024,before,265.893359375,280.13232421875,263.14443359374997,258.288818359375,274.385009765625,258.07919921875,280.86630859375,277.299658203125,263.7251953125
wasm-gc,seeded,1024,after,269.01835937500005,295.08247070312495,277.038818359375,283.31552734375003,289.053173828125,274.3765625,303.088916015625,266.603857421875,271.93598632812495
wasm-gc,reverse_leaf,10000,before,18057.96875,18390.325,17503.100000000002,17522.10625,16764.78125,17125.31875,17824.337499999998,19700.868749999998,16992.3
wasm-gc,reverse_leaf,10000,after,797.5375,1607.55625,889.43125,761.4,488.56249999999994,808.98125,555.9125,560.2375,611.375
js,seeded,1,before,1.0547172546386732,1.0045257568359385,0.9541778564453127,0.988428497314453,0.9869178771972649,0.9734687805175792,0.9628952026367182,0.9518264770507802,0.9635726928710966
js,seeded,1,after,0.8866737365722651,0.9020622253417959,0.8859390258789055,0.9145652770996098,0.8938835144042968,0.8874412536621097,0.8877647399902332,0.9113014221191416,0.9135910034179691
js,seeded,5,before,2.707279968261721,3.199908447265625,2.629460144042972,2.634737396240233,2.6707298278808578,3.102660369873049,2.74391174316406,2.6705406188964815,2.8292160034179696
js,seeded,5,after,1.243695831298828,1.8577812194824246,2.3416938781738277,2.4334884643554684,2.4700668334960985,2.6121887207031307,2.335709381103515,2.3353897094726546,2.328691864013674
js,seeded,1024,before,1723.6295410156242,1657.0083496093737,1743.1539550781245,1790.6120605468736,1736.1194335937498,1682.0020019531264,1686.0676269531255,1712.724072265626,1702.356884765628
js,seeded,1024,after,308.1180175781251,329.5871093749998,309.2420898437505,319.81469726562574,348.3213867187498,315.7383300781245,339.7578125000002,317.56557617187565,340.0300781249994
js,reverse_leaf,10000,before,233872.7062500002,239726.73124999984,253796.44999999984,233776.50625000024,224073.8999999994,224746.05000000066,233701.30625000002,231719.43750000081,231048.95000000033
js,reverse_leaf,10000,after,865.6750000000102,962.099999999964,911.1624999999322,1033.53125000001,853.8937499999975,978.7812499999973,880.9250000000475,892.8499999999531,995.7500000000437
```

</details>

The original sorted implementation moves `2 × sum(0..9999) = 99,990,000` array
slots in the reverse leaf. This count follows from inserting each new candidate
at the front of both arrays. The heap appends each result and adjusts along a path
from that slot toward the root.

### Radius count

The same release commands also run a separate `count_within` benchmark on a 1,000 by 100
integer grid with `leaf_size = 16` and the Euclidean metric. Point `i` is
`[i % 1000, i / 1000]` using integer arithmetic before conversion to `Double`.
The 64 query locations are `[(i * 37) % 1000, (i * 19) % 100]`. The dense radius
is positive infinity and returns 100,000 matches per query. The sparse radius is zero
and returns one. Every count is checked against the collected result length before timing.

On Windows with an Intel Core i9-14900HX, Moon and moonrun
`0.1.20261207 (454d7df)`, and Node.js v24.15.0, identical benchmark code was run against
the original and current implementations. Tree construction is timed separately. After
256 sparse warm-up batches and 5 dense warm-up batches, each sample divides the monotonic
clock time for one batch by its 64 queries. The table shows the median of nine samples
per version and scenario from runs launched consecutively for each backend.
In `examples/bench/radius_count.mbt`, both `kdtree_us` (`count_within`) and
`collect_us` (`within_radius(...).length()`) now use this same warm-up and
9-batch median sampling.

| Target | Scenario | Before (µs/query) | After (µs/query) | Change |
|---|---|---:|---:|---:|
| `wasm-gc` | dense | 7395.845312 | 0.117188 | 63,111× faster |
| `wasm-gc` | sparse | 1.243750 | 1.162500 | 6.53% lower |
| `js` | dense | 10100.084375 | 0.303125 | 33,320× faster |
| `js` | sparse | 2.314062 | 2.239062 | 3.24% lower |

The initial Wasm GC runs were separated by a session interruption. The sparse median
went from 0.967187 to 1.189063 µs/query, an increase of 22.94%.
The samples from both measurement rounds are included below.

For the dense scenario, both implementations enter only the root and evaluate zero point
distances. Each count goes from 100,000 output index writes to zero and from one sort
call to zero. These are counts of operations in the corresponding code paths.

<details>
<summary>Raw batch samples (µs/query)</summary>

```text
target,scenario,version,9 samples in measurement order
wasm-gc,dense,before,7395.8453125,7563.684375,7520.092187499999,7139.5515625,7511.390625,7518.771875,6954.2671875,6021.95625,6225.631249999999
wasm-gc,dense,after,0.1265625,0.1171875,0.1875,0.125,0.109375,0.109375,0.109375,0.121875,0.109375
wasm-gc,sparse,before,1.4390625000000001,1.2984375,1.24375,1.2359375,1.2312500000000002,1.2125000000000001,1.40625,1.2625,1.2249999999999999
wasm-gc,sparse,after,1.2921875,1.3078125,1.165625,1.1453125000000002,1.284375,1.1625,1.1312499999999999,1.1515625,1.1484375
js,dense,before,10100.084375000051,10119.687500000055,10816.235937500096,11304.689062500074,10680.2140625,9847.532812500049,9963.470312500021,9464.767187500001,9658.912500000042
js,dense,after,0.3140625001378794,0.3203124999799911,0.3140624999105057,0.3031250000731234,0.2953125001567969,0.29218750000836735,0.296875000003638,0.3031249998457497,0.3171874998315616
js,sparse,before,2.384375000019645,2.3562500000480213,2.2437500000478394,3.4218749999581632,2.314062499976899,2.262500000028922,2.310937499942156,2.2687499999847205,2.668749999997999
js,sparse,after,2.4140625000654836,2.348437499904321,2.275000000054206,2.201562499976717,2.2140625001156877,2.209375000120417,2.1703125000840373,2.4156250001396984,2.239062499938882
wasm-gc-initial,dense,before,4161.925,4221.5625,4171.8703125,4182.8453125,4234.740625,4174.5921875,4821.923437500001,4416.7296875,4261.20625
wasm-gc-initial,dense,after,0.11875,0.11406250000000001,0.121875,0.1171875,0.1109375,0.1078125,0.10625,0.1265625,0.1625
wasm-gc-initial,sparse,before,1.0421874999999998,0.9984374999999999,0.9453125,0.975,0.9671875,0.9671875,0.9609375000000001,0.98125,0.9625000000000001
wasm-gc-initial,sparse,after,1.6265625,1.2453125,1.18125,1.3390625,1.1734375,1.2796874999999999,1.1890625000000001,1.1828125,1.1796875
```

</details>

## How it is verified

### Tested backends

The full test suite passes on all four MoonBit backends: `wasm-gc`, `js` (Node.js), `wasm`
and `native`. CI runs it on each of them in its own job on Ubuntu. The quick start and
the tests also run on Windows and on ARM Linux (`native` included).

```bash
moon test --target wasm-gc
moon test --target js
moon test --target wasm
moon test --target native   # needs a C compiler
```

### Test coverage

* **SciPy 1.15.3 `cKDTree`** provides 860 golden tests generated by `tools/gen_golden.py` as JSON
  and MoonBit literals. The 456 tests on uniform, Gaussian, clustered, and collinear data include
  single and batch k-NN and radius queries, a finite k-NN upper bound, and `query_pairs`.
  Ten more tests cover a seeded integer grid with duplicates at leaf sizes 1, 4, and 32, including
  rectangular queries checked with Chebyshev balls on scaled coordinates. The 52 boundary tests
  use the same leaf sizes for singleton and coincident sets, 1-D signed zeros, and a 20-D integer
  grid with duplicates. They cover oversized `k`, queries at data points, zero-radius searches
  and pairs, and boxes collapsed to a point. The grid and boundary k-NN references sort
  equal-distance candidates by index before taking the first k. Indices match exactly in order.
  The boundary distances match exactly; the earlier fixtures use a relative tolerance of 1e-12.
  The 16 CLI JSON tests check the parsed single and batch nearest and radius results, box matches,
  and pairs on a seeded integer grid with duplicates. At leaf sizes 1, 4, and 32, indices, order,
  and distances match exactly. One reviewer quick-start test checks the pickup-site k-NN result
  through the library API, with exact indices, order, and distances against SciPy and `brute_knn`.
  Twelve more tests check unbounded and bounded k-NN, radius, and pairs for all three metrics
  on integer grids with duplicates: SciPy runs at unit scale, while the generated fixtures rescale
  coordinates, bounds, and distances by powers of two and order distances that overflow to `inf`
  by index, requiring exact indices, order, and returned distances.
  Twelve pair-count tests check scalar and cumulative results for all three metrics on integer
  grids, duplicates, and continuous points, including cross-joins and self-joins. Six periodic
  tests check 2-D uniform and 3-D per-axis seam/corner fixtures across all three metrics for
  unbounded and bounded k-NN, radius queries, pairs, and neighbor counts. Seven DBSCAN example
  tests in [`examples/dbscan`](examples/dbscan) compare per-point cluster and noise labels
  against the deterministic SciPy `cKDTree` reference in `tools/golden_dbscan.py`.
* **Randomized differential tests** add 288 seeded point sets (NumPy seed `20261272`), one for each
  combination of dimensions 1–8, L1/L2/L∞, Cartesian/uniform-period/per-axis-period geometry,
  continuous points or integer grids with duplicates, and two point-count ranges (2–16 and
  17–64). Each case has three queries checked against SciPy and exhaustive search at leaf sizes
  1, 4, and 32. The cases sample `k` from 1 to five above the point count and use random radii,
  zero radii at a stored point, and exact nonzero radii across a periodic seam with an out-of-box
  query. Neighbor indices, ordering, and radius matches agree exactly after equal-distance k-NN
  candidates from SciPy are sorted by index before selecting the first `k`. Distances match
  exactly on grids and on the Cartesian continuous cases outside 8-D L2. SciPy accumulates
  the Cartesian squared distances in four lanes, which changes the addition order in 8-D.
  Across a periodic seam, SciPy subtracts the rounded separation from the period, while this
  library adds the two gaps to the seam. Continuous periodic distances and continuous 8-D
  Cartesian L2 distances use a relative tolerance of `1e-12`.
* **Exhaustive search** checks 2,700 k-NN, 900 radius, and 300 box queries on random point sets,
  including integer grids and duplicate points, across all metrics and several leaf sizes.
  Batch tests also compare 2,592 k-NN and 864 radius results with single queries and exhaustive
  search at leaf sizes 1, 4, 8, and 16. Indices, ordering, and distances match exactly.
  Boundary tests add 1,296 k-NN, 864 radius, and 144 box comparisons on seeded 1-D and 20-D data
  across leaf sizes 1, 4, and 32. They also check empty sets, `k = 0`, non-finite coordinates, and
  exact matches at zero radius when squared distances would underflow. Tests at four distance
  scales add 1,944 k-NN, 1,944 radius, and 216 pair comparisons on seeded continuous and grid
  data with duplicates, requiring exact indices, order, and returned distances including `inf`
  when the distance exceeds the range of `Double`.
  The CLI JSON test checks 432 nearest results, 432 radius results, 144 boxes, and 108 pair
  searches on seeded grids with duplicates for L1, L2, and L∞ at leaf sizes 1, 4, and 32,
  comparing parsed indices, order, and distances exactly against `brute_*`.
  Pair-count tests sum `brute_radius` results on seeded continuous and grid data for both
  cross-joins and self-joins, with additional checks for extreme magnitudes and 64-bit counts.
  Periodic tests compare k-NN, radius, seam-crossing boxes, pairs, `distance_to`, and neighbor
  counts against an exhaustive toroidal search across random 1-D to 4-D uniform and per-axis
  tori, plus validation, wrapping, and pruning checks.
* **Tree layout and depth** tests compare every node and the point permutation with the former
  recursive builder on 60 seeded cases at four leaf sizes, plus two cases that exercise the
  sliding fallback. Stress tests build and query separate sets of 100,000 collinear points and
  100,000 coincident points, and traverse a tree with 1,000 levels.

Candidate regression tests compare k-NN against exhaustive search and both original traversal
counts for capacities 32 and 33, oversized k, ties, distance overflow, and exclusive finite bounds
across several leaf sizes. Branch and error-path tests in `coverage_test.mbt` exercise
`empty_dim` validation, L2 scaling clamps, `Neighbor::compare_to`, invalid `leaf_size` / bounds /
radii / box corners / `distance_to` indices, `with_stats` variants, max-heap tie-breaking, and
periodic antipode / wrapped-box / `count_neighbors` edge cases. CLI CSV regression tests cover
column order, duplicate column selection, quoted fields, diagnostic line numbers, and error
precedence.

Golden regeneration was verified with CPython 3.13.5, NumPy 2.2.6, and SciPy 1.15.3.
Use the formatter bundled with Moon `0.1.20261207 (454d7df)`. From the repository root,
generate the JSON fixtures and raw MoonBit tests first, then run `moon fmt` to reproduce
the checked-in MoonBit formatting before running `moon test`.

```bash
python -m pip install -r tools/requirements.txt   # only to regenerate golden data
python tools/gen_golden.py
moon fmt
moon test
```

To collect line coverage locally for the core library package:

```bash
moon test --enable-coverage
moon coverage report
moon coverage analyze
```

## Not in scope

* Approximate nearest-neighbour search (for high-dimensional embeddings where approximate
  results are preferred, see `yiwnagmolu/moonhnsw`)
* Inserting or deleting points after construction (rebuild the tree instead)
* Metrics other than Minkowski p = 1, 2, ∞
* GPU or SIMD acceleration

## Known limitations

* **Ties.** Points at exactly the same distance are returned by increasing index. With SciPy's
  unspecified tie order, the order and the selection at the k-th rank can differ.
* **Padding.** `knn` returns fewer results when the point count or a finite upper bound limits the
  result. SciPy pads missing results with distance `inf` and index `n` and can use the same marker
  for distances that overflow during its computation.
* **Floating-point bounds.** L2 decisions use rounded distances. SciPy 1.15.3 compares squared
  distances and can differ at a rounded boundary or when squaring overflows or underflows.
* **Unbalanced trees.** Exponentially spaced points can produce a tree whose depth grows with
  the number of points. Construction, queries, and depth reporting use explicit stacks with
  auxiliary storage proportional to depth in the worst case. Repeatedly peeling off a single
  point during construction can take quadratic time for a fixed dimension.

## Related packages

Spatial indexes on mooncakes.io answer different questions. `yiwnagmolu/moonhnsw` returns
approximate neighbours for high-dimensional embeddings. `LING71671/moon_strtree`,
`tc-adventureking/rbush` and `ZYK-ai-nb/moon-geo` are R-trees that index rectangles and
geometries by overlap. `varalla/supercluster` groups map markers by zoom level and keeps 2-D
k-d trees internally for that purpose. `kdtree` indexes points of any dimension and returns exact
nearest neighbours, radius sets and pair counts under three metrics, also with periodic
boundaries, with SciPy `cKDTree` as the reference for every query.

## Development notes

The root package keeps point storage in `points.mbt`, distance calculations in `metric.mbt`,
query argument checks in `validation.mbt`, k-NN candidates in `knn_candidates.mbt`, periodic
boundary handling in `periodic.mbt`, geometry dispatch in `geometry.mbt`, and the
dual-tree pair count in `count_neighbors.mbt`.
The exhaustive queries in `brute.mbt` share argument checks with the tree and scan each point
independently of tree traversal.

AI tools were used to help write code, tests, and documentation. The design (sliding-midpoint
tree, deterministic tie order, brute-force reference) and the verification method are the
author's, and every result is checked by the tests above.

## Third-party projects

This is an independent implementation. No source code is copied from the projects below.

| Project | License | Used for |
|---|---|---|
| [SciPy 1.15.3 `cKDTree`](https://github.com/scipy/scipy/tree/v1.15.3/scipy/spatial/ckdtree) | [BSD-3-Clause](https://github.com/scipy/scipy/blob/v1.15.3/LICENSE.txt) | Reference results of the golden tests, including rectangular queries on scaled coordinates and periodic boundaries (`boxsize`). The dual-tree pair count follows the box pruning [documented for `count_neighbors`](https://docs.scipy.org/doc/scipy-1.15.3/reference/generated/scipy.spatial.cKDTree.count_neighbors.html). The floating-point comparison refers to its [`distance.h`](https://github.com/scipy/scipy/blob/v1.15.3/scipy/spatial/ckdtree/src/distance.h) |
| [NumPy 2.2.6](https://github.com/numpy/numpy/tree/v2.2.6) | [BSD-3-Clause](https://github.com/numpy/numpy/blob/v2.2.6/LICENSE.txt) | Seeded random points and queries in the golden data |
| [MoonBit core](https://github.com/moonbitlang/core) | [Apache-2.0](https://github.com/moonbitlang/core/blob/main/LICENSE) | Run-time dependency (`json`, `random`, `bench`, `env`, `math`). Its [`math.hypot`](https://github.com/moonbitlang/core/tree/main/math) is the reference for scaling Euclidean norms by powers of two, a method it attributes to [musl](https://musl.libc.org/) (MIT) |
| [`moonbitlang/x` 0.5.10](https://mooncakes.io/docs/moonbitlang/x) | [Apache-2.0](https://mooncakes.io/docs/moonbitlang/x) | Run-time dependency: file reading in `cmd/main` |

## References

* The [pair-count fixtures](testdata/golden/count_neighbors.json) and the
  [randomized differential fixture](testdata/golden/random_differential.json) are synthetic data
  generated for this project ([MIT](LICENSE)).
* [Reviewer quick-start pickup sites](examples/quickstart/points.csv) — fictional labels and
  city-grid coordinates created for this project ([MIT](LICENSE)).
* [Sample city coordinates](examples/cities.csv) and [sample city queries](examples/city_queries.csv) —
  approximate rounded longitude/latitude coordinates for 15 Chinese cities compiled as sample
  inputs for this project ([MIT](LICENSE)).
* The distance-scale integer grids and search workload sampler are synthetic fixtures created
  for this project. [Grid fixture](testdata/golden/distance_scales.json),
  [workload sampler](examples/work_stats/main.mbt), [MIT](LICENSE).
* The [radius-count benchmark grid](examples/bench/radius_count.mbt) is synthetic data created
  for this project ([MIT](LICENSE)).
* The [reverse single-leaf k-NN benchmark](examples/bench/knn_heap.mbt) is synthetic data
  created for this project. The [array-backed binary max-heap](knn_candidates.mbt) is implemented
  here under [MIT](LICENSE) using the standard
  [binary heap structure described by NIST](https://xlinux.nist.gov/dads/HTML/binaryheap.html).
* J. L. Bentley (1975), "Multidimensional binary search trees used for associative searching",
  *Communications of the ACM* 18(9).
* J. H. Friedman, J. L. Bentley, R. A. Finkel (1977), "An algorithm for finding best matches in
  logarithmic expected time", *ACM Transactions on Mathematical Software* 3(3).
* S. Maneewongvatana, D. M. Mount (1999), "It's okay to be skinny, if your friends are fat",
  4th CGC Workshop on Computational Geometry.
* M. Ester, H.-P. Kriegel, J. Sander, X. Xu (1996), "A Density-Based Algorithm for Discovering
  Clusters in Large Spatial Databases with Noise", *KDD-96* — DBSCAN algorithm used in
  [`examples/dbscan`](examples/dbscan), with synthetic fixtures created for this project
  ([MIT](LICENSE), [golden fixture](testdata/golden/dbscan.json)).

## License

MIT — see [LICENSE](LICENSE).
