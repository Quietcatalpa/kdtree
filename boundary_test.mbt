///|
test "empty point sets have dimension zero and return empty results" {
  let pts = @kdtree.Points::from_rows([])
  let tree = @kdtree.KdTree::new(pts, leaf_size=1)
  assert_eq(pts.n, 0)
  assert_eq(pts.dim, 0)
  assert_eq(tree.node_count(), 0)
  assert_eq(tree.depth(), 0)
  let q : FixedArray[Double] = []
  let (knn, stats) = tree.knn_with_stats(q, 3)
  assert_eq(knn, [])
  assert_eq(knn, @kdtree.brute_knn(pts, q, 3))
  assert_eq(tree.knn_many([q, q], 3), [knn, knn])
  assert_eq(stats.nodes_visited, 0)
  assert_eq(stats.distance_evals, 0)
  let radius = @kdtree.brute_radius(pts, q, 0.0)
  assert_eq(radius, [])
  assert_eq(tree.within_radius(q, 0.0), radius)
  assert_eq(tree.radius_many([q, q], 0.0), [radius, radius])
  assert_eq(tree.count_within(q, 0.0), radius.length())
  assert_eq(tree.pairs_within(0.0), [])
  assert_eq(tree.within_box(q, q), @kdtree.brute_box(pts, q, q))
  let wrong_dim = @kdtree.KdError::DimensionMismatch(expected=0, got=1)
  assert_eq(batch_error(() => ignore(tree.knn([0.0], 3))), wrong_dim)
  assert_eq(
    batch_error(() => ignore(tree.within_radius([0.0], 0.0))),
    wrong_dim,
  )
  assert_eq(batch_error(() => ignore(tree.within_box(q, [0.0]))), wrong_dim)
  assert_eq(
    batch_error(() => ignore(@kdtree.brute_knn(pts, [0.0], 3))),
    wrong_dim,
  )
}

///|
test "k zero is rejected by both tree and exhaustive search" {
  for rows in [[], [[-0.0]]] {
    let pts = @kdtree.Points::from_rows(rows)
    let tree = @kdtree.KdTree::new(pts)
    let q = FixedArray::make(pts.dim, 0.0)
    let expected = batch_error(() => ignore(@kdtree.brute_knn(pts, q, 0)))
    assert_eq(expected, BadArgument("k must be at least 1, got 0"))
    assert_eq(batch_error(() => ignore(tree.knn(q, 0))), expected)
    assert_eq(batch_error(() => ignore(tree.knn_with_stats(q, 0))), expected)
    assert_eq(batch_error(() => ignore(tree.knn_many([q], 0))), expected)
  }
}

///|
test "non-finite coordinates are rejected in points, queries and box corners" {
  let pts = @kdtree.Points::from_rows([[0.0, 0.0], [1.0, 1.0]])
  let tree = @kdtree.KdTree::new(pts, leaf_size=1)
  let valid : FixedArray[Double] = [0.0, 0.0]
  for value in [@double.not_a_number, @double.infinity, @double.neg_infinity] {
    assert_eq(
      batch_error(() => {
        ignore(@kdtree.Points::from_rows([[1.0, 2.0], [3.0, value]]))
      }),
      NotFinite(point=1, dim=1),
    )
    let q : FixedArray[Double] = [0.0, value]
    let expected = @kdtree.KdError::NotFinite(point=-1, dim=1)
    let checks : Array[() -> Unit raise @kdtree.KdError] = [
      () => ignore(@kdtree.brute_knn(pts, q, 1)),
      () => ignore(@kdtree.brute_radius(pts, q, 1.0)),
      () => ignore(@kdtree.brute_box(pts, q, valid)),
      () => ignore(@kdtree.brute_box(pts, valid, q)),
      () => ignore(tree.knn(q, 1)),
      () => ignore(tree.knn_with_stats(q, 1)),
      () => ignore(tree.knn_many([valid, q], 1)),
      () => ignore(tree.within_radius(q, 1.0)),
      () => ignore(tree.count_within(q, 1.0)),
      () => ignore(tree.radius_many([valid, q], 1.0)),
      () => ignore(tree.within_box(q, valid)),
      () => ignore(tree.within_box(valid, q)),
    ]
    for i, check in checks {
      assert_eq(
        batch_error(check),
        expected,
        msg="coordinate \{value}, check \{i}",
      )
    }
  }
}

///|
test "zero radius matches signed zeros and excludes nearby nonzero points" {
  // Squaring 1e-200 underflows to zero, although the coordinate is nonzero.
  let pts = @kdtree.Points::from_rows([[0.0], [1.0e-200], [-0.0], [-1.0e-200]])
  assert_eq(1.0 / pts.at(0, 0), @double.infinity)
  assert_eq(1.0 / pts.at(2, 0), @double.neg_infinity)
  let metrics : Array[@kdtree.Metric] = [Euclidean, Manhattan, Chebyshev]
  for leaf_size in [1, 4] {
    let tree = @kdtree.KdTree::new(pts, leaf_size~)
    for metric in metrics {
      for r in [0.0, -0.0] {
        let queries : Array[FixedArray[Double]] = [[-0.0], [0.0], [1.0e-200]]
        let expected = queries.map(q => @kdtree.brute_box(pts, q, q))
        assert_eq(expected, [[0, 2], [0, 2], [1]])
        assert_eq(tree.radius_many(queries, r, metric~), expected)
        for i, q in queries {
          assert_eq(@kdtree.brute_radius(pts, q, r, metric~), expected[i])
          assert_eq(tree.count_within(q, r, metric~), expected[i].length())
        }
        assert_eq(tree.pairs_within(r, metric~), [(0, 2)])
      }
    }
  }
}

///|
test "seeded boundary queries agree exactly with exhaustive search" {
  let rng = { s: 20261213UL, }
  let metrics : Array[@kdtree.Metric] = [Euclidean, Manhattan, Chebyshev]
  for trial in 0..<16 {
    let dim = if trial % 2 == 0 { 1 } else { 20 }
    let grid = trial / 2 % 2 == 0
    let sample = random_points(rng, 16 + trial, dim, grid)
    let pts = @kdtree.Points::from_rows(
      Array::makei(sample.n + 2, i => {
        Array::makei(dim, j => sample.at(i % sample.n, j))
      }),
    )
    let random_query = FixedArray::makei(dim, _ => {
      let v = rng.next()
      if grid {
        (v * 6.0).floor()
      } else {
        v * 10.0 - 5.0
      }
    })
    let queries = [pts.point(0), pts.point(1), random_query]
    for leaf_size in [1, 4, 32] {
      let tree = @kdtree.KdTree::new(pts, leaf_size~)
      for i, q in queries {
        let msg = "trial \{trial}, leaf size \{leaf_size}, query \{i}"
        assert_eq(tree.within_box(q, q), @kdtree.brute_box(pts, q, q), msg~)
        for metric in metrics {
          for k in [1, 5, pts.n + 3] {
            assert_eq(
              tree.knn(q, k, metric~),
              @kdtree.brute_knn(pts, q, k, metric~),
              msg~,
            )
          }
          for r in [0.0, 3.0] {
            assert_eq(
              tree.within_radius(q, r, metric~),
              @kdtree.brute_radius(pts, q, r, metric~),
              msg~,
            )
          }
        }
      }
    }
  }
}
