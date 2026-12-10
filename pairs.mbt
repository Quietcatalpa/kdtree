// All pairs of points closer than a distance: a self-join of the tree
// (SciPy `cKDTree.query_pairs`). Each point is queried against the tree and
// only partners with a larger index are kept, so every pair appears once.

///|
/// Pairs `(i, j)` with `i < j` and `distance(p_i, p_j) <= r`, sorted
/// lexicographically.
pub fn KdTree::pairs_within(
  self : KdTree,
  r : Double,
  metric~ : Metric = Euclidean,
) -> Array[(Int32, Int32)] raise KdError {
  if r < 0.0 || r.is_nan() {
    raise BadArgument("radius must be non-negative")
  }
  let out : Array[(Int32, Int32)] = []
  for i in 0..<self.points.n {
    let near = self.within_radius(self.points.point(i), r, metric~)
    for j in near {
      if j > i {
        out.push((i, j))
      }
    }
  }
  out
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
