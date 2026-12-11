# kdtree

Exact nearest-neighbour search for MoonBit: build a k-d tree over a set of points once, then ask
for the k nearest points, everything within a radius, everything inside a box, or every pair of
points closer than a distance — under the L1, L2 or L∞ metric. Every answer is checked against
SciPy's `cKDTree` and against an exhaustive search.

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

Output (real, from the test suite):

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

Use `--radius R` in place of `--k K` for a single or batch radius query. `--box 120,36:123,39`
and `--pairs R` are separate query modes. `--leaf-size N` tunes the tree. Run with `--help`
for the full usage.

### Example program

`moon run examples/knn_classify` classifies 200 held-out points of two interleaved half-moons by a
majority vote of their k nearest training points:

```
k = 1: accuracy 0.985  confusion [99, 1] [2, 98]
k = 5: accuracy 0.98  confusion [99, 1] [3, 97]
k = 15: accuracy 0.98  confusion [99, 1] [3, 97]
```

## API at a glance

| Call | Returns |
|---|---|
| `Points::from_rows(rows)` | validated point set (equal dimensions, finite coordinates) |
| `KdTree::new(points, leaf_size=16)` | the tree |
| `tree.knn(q, k, metric=Euclidean, upper_bound=inf)` | up to `k` `Neighbor { index, distance }`, nearest first |
| `tree.knn_many(queries, k, metric=Euclidean, upper_bound=inf)` | an array of `knn` results in query order |
| `tree.knn_with_stats(q, k, ...)` | the same plus `SearchStats { nodes_visited, distance_evals }` |
| `tree.within_radius(q, r, metric=Euclidean)` | indices with distance `<= r`, ascending |
| `tree.radius_many(queries, r, metric=Euclidean)` | an array of `within_radius` results in query order |
| `tree.within_box(lo, hi)` | indices inside the closed box, ascending |
| `tree.pairs_within(r, metric=Euclidean)` | all `(i, j)`, `i < j`, with distance `<= r`, sorted |
| `tree.count_within(q, r, metric=Euclidean)` | number of points within `r` |
| `brute_knn`, `brute_radius`, `brute_box` | exhaustive reference versions of the queries |
| `Metric::{Manhattan, Euclidean, Chebyshev}` | L1, L2, L∞ |

Both batch methods take `queries : Array[FixedArray[Double]]`, reuse the same query parameters
for every row, and return an empty array for an empty batch with valid parameters.

Errors (`KdError`): `DimensionMismatch`, `NotFinite`, `BadArgument` (k < 1, nonpositive upper
bound, negative radius, `lo > hi`, `leaf_size < 1`).

## How it works

* **Construction (sliding midpoint).** Each node is cut at the middle of the widest side of its
  points' bounding box. If that leaves one side empty, the cut slides to the nearest point, so
  every node shrinks and long thin boxes cannot pile up (Maneewongvatana and Mount 1999; this is
  also SciPy's rule). Leaves hold at most `leaf_size` points; coincident points share one leaf.
* **Search.** A query walks the tree depth first, nearer child first, and skips any subtree whose
  bounding box is already farther than the current k-th best candidate. Distances are compared in
  "reduced" form (sum of squares for L2) and the square root is taken once at the end.
* **Range queries** also report a whole subtree at once when its box lies entirely inside the
  query region.

How much work the tree saves — 20 000 uniform random points, 5 nearest neighbours, averaged over
200 queries (a brute-force search computes 20 000 distances):

| dimension | distances computed | nodes visited |
|---|---|---|
| 2 | 27 | 16 |
| 3 | 55 | 25 |
| 5 | 166 | 65 |
| 8 | 776 | 238 |

The growth with dimension is the curse of dimensionality: k-d trees shine in low dimensions; for
hundreds of dimensions use an approximate index.

## How it is verified

* **Against SciPy 1.15.3 `cKDTree`** (`tools/gen_golden.py` → `testdata/golden/*.json` →
  `golden_gen_test.mbt`, 456 tests): four point sets (500 uniform 2-D points, 300 Gaussian 5-D
  points, 400 points in four 3-D clusters, 200 points on a line), 8 query points each, k = 1, 5, 17
  and a radius query under p = 1, 2, ∞, plus `query_pairs`. The 60 batch tests use
  `query(X, k)` and `query_ball_point(X, r)`, include a finite k-NN upper bound, and compare each
  row to its single-point counterpart. Neighbour indices and radius/pair results match SciPy in
  order. Distances agree to a relative tolerance of 1e-12 (floating-point rounding can differ).
* **Against the exhaustive search**, on random point sets including integer grids full of exact
  ties and duplicate points: more than 2 000 k-NN queries and 1 200 radius/box queries over all
  metrics and several leaf sizes. Batch tests additionally compare 2 592 k-NN and 864 radius
  results with both single-point queries and exhaustive search under all three metrics and leaf
  sizes 1, 4, 8 and 16. Indices, ordering and distances match exactly.

`moon test --frozen` reports 481 passing tests.

```bash
python -m pip install -r tools/requirements.txt   # only to regenerate golden data
python tools/gen_golden.py
moon test --frozen
```

## Not in scope

* Approximate nearest-neighbour search (see `yiwnagmolu/moonhnsw`)
* Inserting or deleting points after construction (rebuild the tree instead)
* Metrics other than Minkowski p = 1, 2, ∞; periodic boundaries
* GPU or SIMD acceleration

## Known limitations

* **Ties.** Points at exactly the same distance are returned by increasing index. SciPy leaves
  their order unspecified, so with exact ties the order can differ from SciPy (the set is the same).
* **Padding.** When fewer than `k` points exist (or lie within `upper_bound`), `knn` returns fewer
  results; SciPy instead pads with distance `inf` and index `n`.
* **Recursion depth.** Construction and search are recursive. Sliding-midpoint trees are shallow
  on ordinary data (depth 13–14 for 20 000 random points), but adversarial inputs such as points
  whose spacing grows exponentially can make the tree as deep as the number of points.

## Development notes

AI tools were used to help write code, tests and documentation. The design (sliding-midpoint
tree, deterministic tie order, brute-force reference) and the verification method are the
author's, and every result is checked by the tests above.

## References

* SciPy 1.15.3, `scipy.spatial.cKDTree` — reference implementation for the golden tests,
  including `query` and `query_ball_point` for batches (BSD-3-Clause).
* NumPy 2.2.6 — seeded random point sets and query coordinates for the golden data (BSD-3-Clause).
* J. L. Bentley (1975), "Multidimensional binary search trees used for associative searching",
  *Communications of the ACM* 18(9).
* J. H. Friedman, J. L. Bentley, R. A. Finkel (1977), "An algorithm for finding best matches in
  logarithmic expected time", *ACM Transactions on Mathematical Software* 3(3).
* S. Maneewongvatana, D. M. Mount (1999), "It's okay to be skinny, if your friends are fat",
  4th CGC Workshop on Computational Geometry.

## License

MIT — see [LICENSE](LICENSE).
