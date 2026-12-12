///|
priv struct RandomGoldenQuery {
  q : FixedArray[Double]
  radius : Double
  knn_indices : FixedArray[Int32]
  knn_distances : FixedArray[Double]
  radius_indices : FixedArray[Int32]
}

///|
fn check_random_golden(
  rows : Array[Array[Double]],
  boxsize : @kdtree.BoxSize?,
  metric : @kdtree.Metric,
  k : Int32,
  queries : Array[RandomGoldenQuery],
  relative_tolerance~ : Double = 1.0e-12,
) -> Unit raise Error {
  let points = @kdtree.Points::from_rows(rows)
  let lengths = match boxsize {
    None => None
    Some(Uniform(length)) => Some(FixedArray::make(points.dim, length))
    Some(PerAxis(lengths)) => Some(lengths)
  }
  let leaf_sizes = [1, 4, 32]
  let trees = leaf_sizes.map(leaf_size => {
    @kdtree.KdTree::new(points, leaf_size~, boxsize?)
  })
  for qi, query in queries {
    let q = query.q
    let r = query.radius
    let (brute_knn, brute_radius) = match lengths {
      None =>
        (
          @kdtree.brute_knn(points, q, k, metric~).map(nb => {
            (nb.index, nb.distance)
          }),
          @kdtree.brute_radius(points, q, r, metric~),
        )
      Some(lengths) =>
        (
          brute_periodic_knn(points, q, k, lengths, metric, @double.infinity),
          brute_periodic_radius(points, q, r, lengths, metric),
        )
    }
    for i, tree in trees {
      let msg = "query=\{qi}, leaf_size=\{leaf_sizes[i]}"
      let knn = tree.knn(q, k, metric~)
      let radius = tree.within_radius(q, r, metric~)
      assert_eq(knn.map(nb => (nb.index, nb.distance)), brute_knn, msg~)
      assert_eq(radius, brute_radius, msg~)
      assert_scipy_neighbors(
        knn,
        query.knn_indices,
        query.knn_distances,
        relative_tolerance~,
      )
      assert_eq(FixedArray::from_array(radius), query.radius_indices, msg~)
      assert_eq(tree.count_within(q, r, metric~), radius.length(), msg~)
    }
  }
}
