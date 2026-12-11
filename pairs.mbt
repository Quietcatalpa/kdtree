// All pairs of points closer than a distance: a self-join of the tree
// (SciPy `cKDTree.query_pairs`). Each point is queried against the tree and
// only partners with a larger index are kept, so every pair appears once.

///|
/// Totals across the radius searches for all points. A node or distance
/// tested in multiple searches contributes once per search.
pub struct PairSearchStats {
  nodes_visited : Int64
  distance_evals : Int64
}

///|
/// Pairs `(i, j)` with `i < j` and `distance(p_i, p_j) <= r`, sorted
/// lexicographically.
pub fn KdTree::pairs_within(
  self : KdTree,
  r : Double,
  metric~ : Metric = Euclidean,
) -> Array[(Int32, Int32)] raise KdError {
  self.pairs_within_with_stats(r, metric~).0
}

///|
/// `pairs_within` with totals for the underlying radius searches.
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

///|
/// Number of points within distance `r` of `q` (boundary included).
pub fn KdTree::count_within(
  self : KdTree,
  q : FixedArray[Double],
  r : Double,
  metric~ : Metric = Euclidean,
) -> Int32 raise KdError {
  self.within_radius(q, r, metric~).length()
}
