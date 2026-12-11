///|
fn check_periodic_golden(
  points : @kdtree.Points,
  boxsize : @kdtree.BoxSize,
  queries : Array[FixedArray[Double]],
  metric : @kdtree.Metric,
  k : Int32,
  want_idx : Array[FixedArray[Int32]],
  want_dist : Array[FixedArray[Double]],
  want_bounded_idx : Array[FixedArray[Int32]],
  want_bounded_dist : Array[FixedArray[Double]],
  want_radius : Array[FixedArray[Int32]],
  want_pairs : FixedArray[Int32],
  radii : Array[Double],
  want_counts : Array[Int64],
) -> Unit raise Error {
  let bound = radii[2]
  for leaf_size in [1, 4, 32] {
    let tree = @kdtree.KdTree::new(points, leaf_size~, boxsize~)
    let knn_batch = tree.knn_many(queries, k, metric~)
    let bounded_batch = tree.knn_many(queries, k, metric~, upper_bound=bound)
    let radius_batch = tree.radius_many(queries, bound, metric~)
    for i, q in queries {
      let msg = "leaf_size=\{leaf_size}, query=\{i}"
      let knn_single = tree.knn(q, k, metric~)
      assert_scipy_neighbors(knn_single, want_idx[i], want_dist[i])
      assert_eq(knn_batch[i], knn_single, msg~)
      let bounded_single = tree.knn(q, k, metric~, upper_bound=bound)
      assert_scipy_neighbors(
        bounded_single,
        want_bounded_idx[i],
        want_bounded_dist[i],
      )
      assert_eq(bounded_batch[i], bounded_single, msg~)
      let radius_single = tree.within_radius(q, bound, metric~)
      assert_eq(FixedArray::from_array(radius_single), want_radius[i], msg~)
      assert_eq(radius_batch[i], radius_single, msg~)
      assert_eq(
        tree.count_within(q, bound, metric~),
        radius_single.length(),
        msg~,
      )
    }
    let pairs = tree.pairs_within(bound, metric~)
    assert_eq(pairs.length() * 2, want_pairs.length())
    for p in 0..<pairs.length() {
      assert_eq(
        pairs[p],
        (want_pairs[2 * p], want_pairs[2 * p + 1]),
        msg="pair \{p}",
      )
    }
    assert_eq(tree.count_neighbors_many(tree, radii, metric~), want_counts)
    for r in 0..<radii.length() {
      assert_eq(tree.count_neighbors(tree, radii[r], metric~), want_counts[r])
    }
  }
}
