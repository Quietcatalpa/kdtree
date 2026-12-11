// All pairs of points closer than a distance: a self-join of the tree
// (SciPy `cKDTree.query_pairs`). Each point is queried against the tree and
// only partners with a larger index are kept, so every pair appears once.

///|
/// Totals summed across the per-point radius searches of `pairs_within_with_stats`.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0], [1.0], [4.0]])
///   let (_, stats) = @kdtree.KdTree::new(pts).pairs_within_with_stats(1.0)
///   assert_true(stats.nodes_visited >= 1L)
/// }
/// ```
pub struct PairSearchStats {
  /// Total tree nodes entered across all point radius searches.
  nodes_visited : Int64
  /// Total point distance calculations across all point radius searches.
  distance_evals : Int64
}

///|
/// Returns all pairs `(i, j)` with `i < j` and `distance(p_i, p_j) <= r`, sorted
/// lexicographically (matching SciPy's `cKDTree.query_pairs`).
///
/// Parameters:
/// - `r`: Maximum pair distance (inclusive); must be non-negative and not `NaN`.
/// - `metric`: Distance metric (default `Euclidean`).
///
/// Errors:
/// - `KdError::BadArgument` if `r < 0.0` or `r.is_nan()`.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0], [1.0], [4.0]])
///   assert_eq(@kdtree.KdTree::new(pts).pairs_within(1.0), [(0, 1)])
/// }
/// ```
pub fn KdTree::pairs_within(
  self : KdTree,
  r : Double,
  metric~ : Metric = Euclidean,
) -> Array[(Int32, Int32)] raise KdError {
  self.pairs_within_with_stats(r, metric~).0
}

///|
/// Runs `pairs_within` and also returns 64-bit `PairSearchStats` totals.
///
/// Parameters:
/// - `r`: Maximum pair distance (inclusive); must be non-negative and not `NaN`.
/// - `metric`: Distance metric (default `Euclidean`).
///
/// Errors:
/// - `KdError::BadArgument` if `r < 0.0` or `r.is_nan()`.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0], [1.0]])
///   let (pairs, stats) = @kdtree.KdTree::new(pts).pairs_within_with_stats(1.0)
///   assert_eq(pairs, [(0, 1)])
///   assert_true(stats.nodes_visited > 0L)
/// }
/// ```
pub fn KdTree::pairs_within_with_stats(
  self : KdTree,
  r : Double,
  metric~ : Metric = Euclidean,
) -> (Array[(Int32, Int32)], PairSearchStats) raise KdError {
  check_radius_arg(r)
  let out : Array[(Int32, Int32)] = []
  let mut nodes_visited = 0L
  let mut distance_evals = 0L
  for i in 0..<self.points.n {
    let (near, stats) = self.within_radius_with_stats(
      self.points.point(i),
      r,
      metric~,
    )
    nodes_visited += stats.nodes_visited.to_int64()
    distance_evals += stats.distance_evals.to_int64()
    for j in near {
      if j > i {
        out.push((i, j))
      }
    }
  }
  (out, { nodes_visited, distance_evals, })
}
