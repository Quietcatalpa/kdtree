# kdtree

Exact nearest-neighbour search for MoonBit: build a k-d tree over a set of points once, then ask
for the k nearest points, everything within a radius, everything inside a box, or every pair of
points within a distance — under the L1, L2 or L∞ metric.

## Quick start for reviewers / 评审快速上手

1. Install [MoonBit](https://www.moonbitlang.com/download) and run `moon version`.
   The example was verified with `moon 0.1.20261207`.
   安装 MoonBit 并运行 `moon version`，本示例使用上述版本验证。
2. Clone the repository and enter its root. 克隆仓库并进入根目录。

   ```text
   git clone https://github.com/Quietcatalpa/kdtree.git
   cd kdtree
   ```

3. Run `bash examples/quickstart/run.sh` or `./examples/quickstart/run.ps1` in PowerShell.
   在 Bash 或 PowerShell 中运行对应脚本。

   ```text
   OK: output matches expected_output.txt
   ```

The example finds the three nearest pickup sites on a city grid. The request, input files and
expected CLI output are described in the [bilingual request / 双语验收说明](examples/quickstart/REQUEST.md).

## Project overview

The test suite compares query results with SciPy's `cKDTree` and exhaustive search.

MoonBit already has an approximate nearest-neighbour index (`yiwnagmolu/moonhnsw`, HNSW), which is
the right tool for high-dimensional embeddings but may return near neighbours instead of the
nearest ones. This library answers exactly, which is what low-dimensional data (map coordinates,
2-D/3-D geometry, a handful of features) usually needs.

> Status: all features below are implemented and tested (MoonBit Hackathon 2026, December round).

## Install

```bash
moon add Quietcatalpa/kdtree
```

## Quick start

```moonbit
let pts = @kdtree.Points::from_rows([[116.40, 39.90], [117.20, 39.13], [114.51, 38.04], [121.47, 31.23]])
let tree = @kdtree.KdTree::new(pts)
for nb in tree.knn([116.0, 39.5], 2) { println("index \{nb.index}  distance \{nb.distance}") }
```

The example prints the following:

```
index 0  distance 0.565685424949241
index 1  distance 1.25574678976297
```

`tree.within_radius([116.0, 39.5], 1.5)` gives `[0, 1]` and
`tree.within_box([114.0, 38.0], [118.0, 40.0])` gives `[0, 1, 2]`.

### Command line

```bash
moon run --frozen cmd/main -- --points examples/cities.csv --label city --query 121.5,37.5 --k 3 --metric l1
```

```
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
moon run --frozen cmd/main -- --points examples/cities.csv --label city --queries examples/city_queries.csv --k 2 --metric l1
```

```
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
moon run --frozen cmd/main -- --points examples/cities.csv --label city --query 116.4,39.9 --radius 0
```

```
1 of 15 points within 0 (L2)
Beijing       0
```

`--box 120,36:123,39` and `--pairs R` are separate query modes. `--leaf-size N` tunes the
tree. Run with `--help` for the full usage.

#### JSON output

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
An infinite radius or distance is represented by the JSON string `"Infinity"`.

`stats.nodes_visited` counts nodes entered after pruning. `stats.distance_evals` counts point
distance calculations during the search. A subtree accepted in full contributes one node and
zero point distance calculations. Box searches always have zero distance evaluations.

```bash
moon run --frozen cmd/main -- --points examples/cities.csv --label city --query 121.5,37.5 --k 2 --metric l1 --json
```

```json
{"mode":"nearest","columns":["lon","lat"],"point_count":15,"metric":"l1","k":2,"queries":[{"query":[121.5,37.5],"neighbors":[{"index":6,"label":"Yantai","distance":0.0899999999999963},{"index":5,"label":"Weihai","distance":0.6300000000000026}],"stats":{"nodes_visited":1,"distance_evals":15}}]}
```

```bash
moon run --frozen cmd/main -- --json --points examples/cities.csv --label city --queries examples/city_queries.csv --radius 0.1
```

```json
{"mode":"radius","columns":["lon","lat"],"point_count":15,"metric":"l2","radius":0.1,"queries":[{"query":[121.5,37.5],"neighbors":[{"index":6,"label":"Yantai","distance":0.06403124237432574}],"stats":{"nodes_visited":1,"distance_evals":15}},{"query":[116.4,39.9],"neighbors":[{"index":0,"label":"Beijing","distance":0}],"stats":{"nodes_visited":1,"distance_evals":15}}]}
```

### Example program

`moon run --frozen examples/knn_classify` classifies 200 held-out points of two interleaved half-moons by a
majority vote of their k nearest training points:

```
k = 1: accuracy 0.985  confusion [99, 1] [2, 98]
k = 5: accuracy 0.98  confusion [99, 1] [3, 97]
k = 15: accuracy 0.98  confusion [99, 1] [3, 97]
```

## API at a glance

| Call | Returns |
|---|---|
| `Points::from_rows(rows)` | validated point set with equal row lengths and finite coordinates, or a zero-dimensional point set for `[]` |
| `KdTree::new(points, leaf_size=16)` | the tree, with zero nodes for an empty point set |
| `tree.node_count()`, `tree.depth()` | total nodes and deepest leaf level (0 for an empty tree) |
| `tree.knn(q, k, metric=Euclidean, upper_bound=inf)` | up to `k` `Neighbor { index, distance }` strictly within the bound, ordered by distance then index. Requires `k >= 1` |
| `tree.knn_many(queries, k, metric=Euclidean, upper_bound=inf)` | an array of `knn` results in query order |
| `tree.knn_with_stats(q, k, ...)` | the same plus `SearchStats { nodes_visited, distance_evals }` |
| `tree.within_radius(q, r, metric=Euclidean)` | indices with distance `<= r`, ascending. At `r = 0`, returns exact coordinate matches |
| `tree.within_radius_with_stats(q, r, ...)` | the same indices plus `SearchStats` |
| `tree.radius_many(queries, r, metric=Euclidean)` | an array of `within_radius` results in query order |
| `tree.within_box(lo, hi)` | indices inside the closed box, ascending |
| `tree.within_box_with_stats(lo, hi)` | the same indices plus `SearchStats` with `distance_evals = 0` |
| `tree.pairs_within(r, metric=Euclidean)` | all `(i, j)`, `i < j`, with distance `<= r`, sorted |
| `tree.pairs_within_with_stats(r, ...)` | the same pairs plus `PairSearchStats` with 64-bit `nodes_visited` and `distance_evals` totals |
| `tree.count_within(q, r, metric=Euclidean)` | number of points within `r` |
| `brute_knn`, `brute_radius`, `brute_box` | exhaustive reference versions of the queries |
| `Metric::{Manhattan, Euclidean, Chebyshev}` | L1, L2, L∞ |

Both batch methods take `queries : Array[FixedArray[Double]]`, reuse the same query parameters
for every row, and return an empty array for an empty batch with valid parameters.

For an empty tree, use `[]` as the query point and as each box corner. Valid searches return
empty results, and counts and search statistics return zero. A nonempty query vector or box
corner on this tree raises `DimensionMismatch`. When `k` exceeds the point count, k-NN returns
every point within the upper bound. A zero-radius query includes a point at the query coordinates
and all its duplicates. Coordinates `-0.0` and `0.0` compare equal.

`KdError::NotFinite` reports NaN or either infinity in a point row, query point or box corner.
`KdError::DimensionMismatch` reports a row or query dimension mismatch.
`KdError::BadArgument` covers `k < 1`, nonpositive or NaN upper bounds, negative or NaN radii,
inverted boxes and `leaf_size < 1`.

## How it works

* **Construction (sliding midpoint).** Each node is cut at the middle of the widest side of its
  points' bounding box. If that leaves one side empty, the cut slides to an extreme point so each
  child is smaller (Maneewongvatana and Mount 1999). An explicit stack builds nodes in preorder.
  Leaves hold at most `leaf_size` points unless all points in a leaf coincide.
* **Search.** Queries use an explicit stack. k-NN visits the nearer child first and skips subtrees
  whose bounding box is farther than the current k-th best candidate. It compares reduced
  distances (sum of squares for L2) and takes square roots for the returned neighbours.
* **Range queries** also report a whole subtree at once when its box lies entirely inside the
  query region.

The table shows mean work over 200 k-NN queries with 20,000 uniform points and k = 5. Each
dimension starts with seed 11 from `stats_test.mbt` and samples coordinates in `[-5, 5)`.
Brute-force search computes 20,000 distances per query.

| dimension | distances computed | nodes visited |
|---|---|---|
| 2 | 27.27 | 16.25 |
| 3 | 57.615 | 25.365 |
| 5 | 173.06 | 66.005 |
| 8 | 804.675 | 255.39 |

### Performance

These release-mode measurements were taken on the author's Windows laptop (Intel Core
i9-14900HX) with Moon `0.1.20261207` (`454d7df`, 2026-12-07). The `wasm-gc` target ran with the
matching `moonrun` and the `js` target ran with Node.js v24.15.0.

```bash
moon run --frozen --release --target wasm-gc examples/bench
moon run --frozen --release --target js examples/bench
```

The benchmark generates points and 64 query vectors with a fixed ChaCha8 seed. Each coordinate
is uniform in `[0, 1)`. Both methods use the same Euclidean queries, and the tree uses
`leaf_size = 16`. Build time averages five calls to `KdTree::new` after one warm-up build.
Point generation and conversion to `Points` are outside the timed region.

For each k, an untimed pass checks that `knn` and `brute_knn` return identical indices,
ordering and distances. The tree then gets 64 more untimed passes. The mean query time is
the elapsed time from the `@bench` monotonic clock divided by the number of queries, with
256 timed passes for the tree and three for brute force. The `brute_knn` baseline scans and
sorts all points for each query and requires no build step.

#### `wasm-gc`

| Points | Dimensions | k | KD-tree build (ms) | KD-tree query (µs) | Brute-force query (µs) | Query speedup |
|---:|---:|---:|---:|---:|---:|---:|
| 10,000 | 2 | 1 | 0.93 | 0.578 | 729.93 | 1,262× |
| 10,000 | 2 | 5 | 0.93 | 0.625 | 741.36 | 1,186× |
| 10,000 | 3 | 1 | 1.00 | 0.648 | 770.18 | 1,189× |
| 10,000 | 3 | 5 | 1.00 | 1.193 | 755.99 | 634× |
| 10,000 | 5 | 1 | 1.17 | 1.928 | 753.56 | 391× |
| 10,000 | 5 | 5 | 1.17 | 4.219 | 755.40 | 179× |
| 10,000 | 8 | 1 | 1.67 | 11.827 | 784.42 | 66× |
| 10,000 | 8 | 5 | 1.67 | 20.970 | 784.62 | 37× |
| 100,000 | 2 | 1 | 10.56 | 0.763 | 10290.75 | 13,494× |
| 100,000 | 2 | 5 | 10.56 | 0.687 | 10541.95 | 15,345× |
| 100,000 | 3 | 1 | 12.37 | 0.870 | 10499.24 | 12,065× |
| 100,000 | 3 | 5 | 12.37 | 1.601 | 10204.52 | 6,373× |
| 100,000 | 5 | 1 | 16.87 | 3.384 | 10430.75 | 3,083× |
| 100,000 | 5 | 5 | 16.87 | 6.826 | 10680.46 | 1,565× |
| 100,000 | 8 | 1 | 21.61 | 25.333 | 10856.54 | 429× |
| 100,000 | 8 | 5 | 21.61 | 47.503 | 10867.25 | 229× |

#### `js`

| Points | Dimensions | k | KD-tree build (ms) | KD-tree query (µs) | Brute-force query (µs) | Query speedup |
|---:|---:|---:|---:|---:|---:|---:|
| 10,000 | 2 | 1 | 1.89 | 0.939 | 974.94 | 1,039× |
| 10,000 | 2 | 5 | 1.89 | 1.036 | 988.46 | 954× |
| 10,000 | 3 | 1 | 2.01 | 1.020 | 956.72 | 938× |
| 10,000 | 3 | 5 | 2.01 | 2.132 | 958.14 | 449× |
| 10,000 | 5 | 1 | 2.49 | 3.212 | 992.49 | 309× |
| 10,000 | 5 | 5 | 2.49 | 6.755 | 966.94 | 143× |
| 10,000 | 8 | 1 | 3.56 | 17.208 | 994.13 | 58× |
| 10,000 | 8 | 5 | 3.56 | 31.386 | 999.78 | 32× |
| 100,000 | 2 | 1 | 20.84 | 1.197 | 14264.42 | 11,914× |
| 100,000 | 2 | 5 | 20.84 | 1.576 | 13969.32 | 8,861× |
| 100,000 | 3 | 1 | 24.82 | 1.355 | 14007.92 | 10,340× |
| 100,000 | 3 | 5 | 24.82 | 3.230 | 14207.57 | 4,399× |
| 100,000 | 5 | 1 | 31.65 | 5.654 | 14129.72 | 2,499× |
| 100,000 | 5 | 5 | 31.65 | 20.203 | 18182.76 | 900× |
| 100,000 | 8 | 1 | 46.14 | 37.840 | 14455.91 | 382× |
| 100,000 | 8 | 5 | 46.14 | 121.351 | 19199.50 | 158× |

Across both targets, the tree queried about 450× to 15,350× faster than the library's
`brute_knn` in 2–3 dimensions and about 32× to 429× faster in 8 dimensions. The speedup drops
as the search ball around the query intersects more node boxes in higher dimensions,
so the tree prunes fewer subtrees.

## How it is verified

* **SciPy 1.15.3 `cKDTree`** provides 535 golden tests generated by `tools/gen_golden.py` as JSON
  and MoonBit literals. The 456 tests on uniform, Gaussian, clustered and collinear data include
  single and batch k-NN and radius queries, a finite k-NN upper bound, and `query_pairs`.
  Ten more tests cover a seeded integer grid with duplicates at leaf sizes 1, 4 and 32, including
  rectangular queries checked with Chebyshev balls on scaled coordinates. The 52 boundary tests
  use the same leaf sizes for singleton and coincident sets, 1-D signed zeros and a 20-D integer
  grid with duplicates. They cover oversized `k`, queries at data points, zero-radius searches
  and pairs, and boxes collapsed to a point. The grid and boundary k-NN references sort
  equal-distance candidates by index before taking the first k. Indices match exactly in order.
  The boundary distances match exactly. The earlier fixtures use a relative tolerance of 1e-12.
  The 16 CLI JSON tests check the parsed single and batch nearest and radius results, box matches,
  and pairs on a seeded integer grid with duplicates. At leaf sizes 1, 4 and 32, indices, order
  and distances match exactly. One reviewer quick-start test checks the pickup-site k-NN result
  through the library API, with exact indices, order and distances against SciPy and `brute_knn`.
* **Exhaustive search** checks 2,700 k-NN, 900 radius and 300 box queries on random point sets,
  including integer grids and duplicate points, across all metrics and several leaf sizes.
  Batch tests also compare 2,592 k-NN and 864 radius results with single queries and exhaustive
  search at leaf sizes 1, 4, 8 and 16. Indices, ordering and distances match exactly.
  Boundary tests add 1,296 k-NN, 864 radius and 144 box comparisons on seeded 1-D and 20-D data
  across leaf sizes 1, 4 and 32. They also check empty sets, `k = 0`, non-finite coordinates and
  exact matches at zero radius when squared distances would underflow.
  The CLI JSON test checks 432 nearest results, 432 radius results, 144 boxes and 108 pair
  searches on seeded grids with duplicates for L1, L2 and L∞ at leaf sizes 1, 4 and 32. It
  compares parsed indices, order and distances exactly against the `brute_*` routines.
* **Tree layout and depth** tests compare every node and the point permutation with the former
  recursive builder on 60 seeded cases at four leaf sizes, plus two cases that exercise the
  sliding fallback. Stress tests build and query separate sets of 100,000 collinear points and
  100,000 coincident points, and traverse a tree with 1,000 levels.

`moon test --frozen` reports 577 passing tests.

```bash
python -m pip install -r tools/requirements.txt   # only to regenerate golden data
python tools/gen_golden.py
moon fmt
moon test --frozen
```

## Not in scope

* Approximate nearest-neighbour search (see `yiwnagmolu/moonhnsw`)
* Inserting or deleting points after construction (rebuild the tree instead)
* Metrics other than Minkowski p = 1, 2, ∞; periodic boundaries
* GPU or SIMD acceleration

## Known limitations

* **Ties.** Points at exactly the same distance are returned by increasing index. With SciPy's
  unspecified tie order, the order and the selection at the k-th rank can differ.
* **Padding.** When fewer than `k` points exist (or lie within `upper_bound`), `knn` returns fewer
  results; SciPy instead pads with distance `inf` and index `n`.
* **Unbalanced trees.** Exponentially spaced points can produce a tree whose depth grows with
  the number of points. Construction, queries and depth reporting use explicit stacks with
  auxiliary storage proportional to depth in the worst case. Repeatedly peeling off a single
  point during construction can take quadratic time for a fixed dimension.

## Development notes

AI tools were used to help write code, tests and documentation. The design (sliding-midpoint
tree, deterministic tie order, brute-force reference) and the verification method are the
author's, and every result is checked by the tests above.

## References

* SciPy 1.15.3, `scipy.spatial.cKDTree` — reference for the golden tests, including
  `query_ball_point` on scaled coordinates for rectangular queries (BSD-3-Clause).
* NumPy 2.2.6 — seeded random point sets and query coordinates for the golden data, including
  the synthetic integer grids with duplicates and the 20-D boundary dataset (BSD-3-Clause).
* [Reviewer quick-start pickup sites](examples/quickstart/points.csv) — fictional labels and
  city-grid coordinates created for this project ([MIT](LICENSE)).
* MoonBit core, `json`, `random` and `bench` — CLI JSON serialization and parsing, seeded
  sampling for randomized CLI comparisons and synthetic benchmark inputs, and monotonic timing
  for the benchmark (Apache-2.0).
* J. L. Bentley (1975), "Multidimensional binary search trees used for associative searching",
  *Communications of the ACM* 18(9).
* J. H. Friedman, J. L. Bentley, R. A. Finkel (1977), "An algorithm for finding best matches in
  logarithmic expected time", *ACM Transactions on Mathematical Software* 3(3).
* S. Maneewongvatana, D. M. Mount (1999), "It's okay to be skinny, if your friends are fat",
  4th CGC Workshop on Computational Geometry.

## License

MIT — see [LICENSE](LICENSE).
