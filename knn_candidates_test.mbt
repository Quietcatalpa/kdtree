///|
fn check_knn_candidates(
  tree : @kdtree.KdTree,
  points : @kdtree.Points,
  q : FixedArray[Double],
  k : Int32,
  upper_bound : Double,
  before : (Int32, Int32),
) -> Array[@kdtree.Neighbor] raise {
  let expected = @kdtree.brute_knn(points, q, k)
  let (found, stats) = tree.knn_with_stats(q, k, upper_bound~)
  let expected = if upper_bound.is_inf() {
    expected
  } else {
    expected.filter(nb => nb.distance < upper_bound)
  }
  let msg = "n=\{points.n}, k=\{k}, leaf size=\{tree.leaf_size}, bound=\{upper_bound}"
  assert_eq(found, expected, msg~)
  assert_eq((stats.nodes_visited, stats.distance_evals), before, msg~)
  found
}

///|
test "k-NN at the sorted and heap capacity boundary" {
  // Each distance occurs twice. Lower indices come from the right child,
  // which is searched second when the two box distances tie.
  let points = @kdtree.Points::from_rows(
    Array::makei(80, i => {
      let r = (40 - i / 2).to_double()
      [if i % 2 == 0 { r } else { -r }]
    }),
  )
  // Each pair records (nodes visited, distances) from the sorted implementation.
  for
    (leaf_size, at_32, at_33, at_bound) in [
      (1, (101, 48), (103, 50), (70, 32)),
      (7, (23, 55), (23, 55), (17, 40)),
      (80, (1, 80), (1, 80), (1, 80)),
    ] {
    let tree = @kdtree.KdTree::new(points, leaf_size~)
    for (k, before) in [(32, at_32), (33, at_33)] {
      ignore(
        check_knn_candidates(tree, points, [0.0], k, @double.infinity, before),
      )
    }
    let bounded = check_knn_candidates(tree, points, [0.0], 33, 17.0, at_bound)
    assert_eq(bounded.length(), 32)
  }
}

///|
test "oversized k uses the point count to choose the candidate order" {
  for (n, split_leaf_nodes) in [(32, 15), (33, 17)] {
    let points = @kdtree.Points::from_rows(
      Array::makei(n, i => [(n - i).to_double()]),
    )
    for (leaf_size, nodes) in [(4, split_leaf_nodes), (n, 1)] {
      let tree = @kdtree.KdTree::new(points, leaf_size~)
      let k = @int.MAX_VALUE
      let queries : Array[FixedArray[Double]] = [[0.0], [20.0]]
      let expected = queries.map(q => {
        check_knn_candidates(tree, points, q, k, @double.infinity, (nodes, n))
      })
      assert_eq(tree.knn_many(queries, k), expected)
    }
  }
}

///|
test "a large k retains overflowing distances in index order only when unbounded" {
  let points = @kdtree.Points::from_rows(
    Array::makei(96, i => {
      if i < 40 {
        [1.5e308, 1.5e308]
      } else if i < 80 {
        [-1.5e308, -1.5e308]
      } else if i % 2 == 0 {
        [3.0, 4.0]
      } else {
        [0.0, 0.0]
      }
    }),
  )
  for
    (leaf_size, unbounded, at_bound) in [
      (1, (7, 96), (4, 8)),
      (16, (5, 96), (3, 16)),
      (96, (1, 96), (1, 96)),
    ] {
    let tree = @kdtree.KdTree::new(points, leaf_size~)
    let q : FixedArray[Double] = [0.0, 0.0]
    let found = check_knn_candidates(
      tree, points, q, 33, @double.infinity, unbounded,
    )
    for i in 0..<17 {
      assert_eq(found[16 + i].index, i)
      assert_eq(found[16 + i].distance, @double.infinity)
    }
    let bounded = check_knn_candidates(tree, points, q, 33, 5.0, at_bound)
    assert_eq(bounded.length(), 8)
  }
}
