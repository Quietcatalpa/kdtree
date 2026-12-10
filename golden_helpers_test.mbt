///|
/// Indices must equal SciPy's exactly; distances may differ in the last bit
/// (SciPy raises the reduced distance to 1/p), so they are compared to 1e-12.
fn check_knn(
  pts : @kdtree.Points,
  q : FixedArray[Double],
  k : Int32,
  metric : @kdtree.Metric,
  want_idx : FixedArray[Int32],
  want_dist : FixedArray[Double],
) -> Unit raise Error {
  let tree = @kdtree.KdTree::new(pts)
  let got = tree.knn(q, k, metric~)
  assert_eq(got.length(), want_idx.length())
  for r in 0..<got.length() {
    assert_eq(got[r].index, want_idx[r], msg="rank \{r}")
    assert_true(
      (got[r].distance - want_dist[r]).abs() <= 1.0e-12 * want_dist[r].abs(),
      msg="distance at rank \{r}: \{got[r].distance} vs \{want_dist[r]}",
    )
  }
}

///|
fn check_radius(
  pts : @kdtree.Points,
  q : FixedArray[Double],
  r : Double,
  metric : @kdtree.Metric,
  want : FixedArray[Int32],
) -> Unit raise Error {
  let tree = @kdtree.KdTree::new(pts)
  assert_eq(FixedArray::from_array(tree.within_radius(q, r, metric~)), want)
}

///|
/// `want` holds SciPy's sorted pairs flattened as i0, j0, i1, j1, ...
fn check_pairs(
  pts : @kdtree.Points,
  r : Double,
  metric : @kdtree.Metric,
  want : FixedArray[Int32],
) -> Unit raise Error {
  let tree = @kdtree.KdTree::new(pts)
  let got = tree.pairs_within(r, metric~)
  assert_eq(got.length() * 2, want.length())
  for k in 0..<got.length() {
    assert_eq(got[k], (want[2 * k], want[2 * k + 1]), msg="pair \{k}")
  }
}
