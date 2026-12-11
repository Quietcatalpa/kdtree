///|
fn check_knn(
  pts : @kdtree.Points,
  q : FixedArray[Double],
  k : Int32,
  metric : @kdtree.Metric,
  want_idx : FixedArray[Int32],
  want_dist : FixedArray[Double],
) -> Unit raise Error {
  let tree = @kdtree.KdTree::new(pts)
  assert_scipy_neighbors(tree.knn(q, k, metric~), want_idx, want_dist)
}

///|
/// Indices must equal SciPy's exactly. Distances allow rounding differences
/// by default; the boundary fixtures require exact equality.
fn assert_scipy_neighbors(
  got : Array[@kdtree.Neighbor],
  want_idx : FixedArray[Int32],
  want_dist : FixedArray[Double],
  relative_tolerance~ : Double = 1.0e-12,
) -> Unit raise Error {
  assert_eq(got.length(), want_idx.length())
  for r in 0..<got.length() {
    assert_eq(got[r].index, want_idx[r], msg="rank \{r}")
    if relative_tolerance == 0.0 || want_dist[r].is_inf() {
      assert_eq(got[r].distance, want_dist[r], msg="distance at rank \{r}")
    } else {
      assert_true(
        (got[r].distance - want_dist[r]).abs() <=
        relative_tolerance * want_dist[r].abs(),
        msg="distance at rank \{r}: \{got[r].distance} vs \{want_dist[r]}",
      )
    }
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
fn check_knn_many(
  pts : @kdtree.Points,
  queries : Array[FixedArray[Double]],
  k : Int32,
  metric : @kdtree.Metric,
  upper_bound : Double,
  want_idx : Array[FixedArray[Int32]],
  want_dist : Array[FixedArray[Double]],
  leaf_size~ : Int32 = 16,
  relative_tolerance~ : Double = 1.0e-12,
) -> Unit raise Error {
  let tree = @kdtree.KdTree::new(pts, leaf_size~)
  let got = tree.knn_many(queries, k, metric~, upper_bound~)
  assert_eq(got.length(), queries.length())
  assert_eq(got.length(), want_idx.length())
  assert_eq(got.length(), want_dist.length())
  for i, row in got {
    assert_scipy_neighbors(row, want_idx[i], want_dist[i], relative_tolerance~)
    assert_eq(
      row,
      tree.knn(queries[i], k, metric~, upper_bound~),
      msg="query \{i}",
    )
  }
}

///|
fn check_radius_many(
  pts : @kdtree.Points,
  queries : Array[FixedArray[Double]],
  r : Double,
  metric : @kdtree.Metric,
  want : Array[FixedArray[Int32]],
  leaf_size~ : Int32 = 16,
) -> Unit raise Error {
  let tree = @kdtree.KdTree::new(pts, leaf_size~)
  let got = tree.radius_many(queries, r, metric~)
  assert_eq(got.length(), queries.length())
  assert_eq(got.length(), want.length())
  for i, row in got {
    assert_eq(FixedArray::from_array(row), want[i], msg="query \{i}")
    assert_eq(row, tree.within_radius(queries[i], r, metric~), msg="query \{i}")
  }
}

///|
fn check_boxes(
  pts : @kdtree.Points,
  queries : Array[FixedArray[Double]],
  half_widths : FixedArray[Double],
  want : Array[FixedArray[Int32]],
  leaf_size~ : Int32,
) -> Unit raise Error {
  let tree = @kdtree.KdTree::new(pts, leaf_size~)
  assert_eq(queries.length(), want.length())
  for i, q in queries {
    let lo = FixedArray::makei(q.length(), j => q[j] - half_widths[j])
    let hi = FixedArray::makei(q.length(), j => q[j] + half_widths[j])
    let got = tree.within_box(lo, hi)
    assert_eq(FixedArray::from_array(got), want[i], msg="query \{i}")
    assert_eq(got, @kdtree.brute_box(pts, lo, hi), msg="query \{i}")
  }
}

///|
/// `want` holds SciPy's sorted pairs flattened as i0, j0, i1, j1, ...
fn check_pairs(
  pts : @kdtree.Points,
  r : Double,
  metric : @kdtree.Metric,
  want : FixedArray[Int32],
  leaf_size~ : Int32 = 16,
) -> Unit raise Error {
  let tree = @kdtree.KdTree::new(pts, leaf_size~)
  let got = tree.pairs_within(r, metric~)
  assert_eq(got.length() * 2, want.length())
  for k in 0..<got.length() {
    assert_eq(got[k], (want[2 * k], want[2 * k + 1]), msg="pair \{k}")
  }
}

///|
fn check_count_neighbors(
  points : @kdtree.Points,
  other : @kdtree.Points?,
  metric : @kdtree.Metric,
  scalar_radius : Double,
  scalar_count : Int64,
  radii : Array[Double],
  cumulative : Array[Int64],
) -> Unit raise Error {
  for (left_size, right_size) in [(1, 4), (4, 1), (32, 32)] {
    let tree = @kdtree.KdTree::new(points, leaf_size=left_size)
    let right = match other {
      Some(pts) => @kdtree.KdTree::new(pts, leaf_size=right_size)
      None => tree
    }
    assert_eq(tree.count_neighbors(right, scalar_radius, metric~), scalar_count)
    assert_eq(tree.count_neighbors_many(right, radii, metric~), cumulative)
  }
}
