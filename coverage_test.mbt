///|
test "KdError displays actionable validation details" {
  let tree = @kdtree.KdTree::new(@kdtree.Points::from_rows([[0.0, 0.0]]))
  let wrong_dim = batch_error(() => ignore(tree.knn([0.0], 1)))
  assert_eq(Show::to_string(wrong_dim), "expected 2 coordinates, got 1")
  let error : Error = wrong_dim
  assert_eq(error.to_string(), "expected 2 coordinates, got 1")

  let invalid_query = batch_error(() => {
    ignore(tree.knn([0.0, @double.not_a_number], 1))
  })
  assert_eq(
    Show::to_string(invalid_query),
    "query or box corner dimension 1 must be finite",
  )

  let invalid_point = batch_error(() => {
    ignore(@kdtree.Points::from_rows([[0.0, @double.infinity]]))
  })
  assert_eq(
    Show::to_string(invalid_point),
    "point 0, dimension 1 must be finite",
  )

  let invalid_k = batch_error(() => ignore(tree.knn([0.0, 0.0], 0)))
  assert_eq(Show::to_string(invalid_k), "k must be at least 1, got 0")
}

///|
test "Points::from_rows validates empty_dim and preserves positive empty_dim" {
  assert_eq(
    batch_error(() => ignore(@kdtree.Points::from_rows([], empty_dim=-1))),
    BadArgument("empty_dim must be non-negative"),
  )
  let pts = @kdtree.Points::from_rows([], empty_dim=3)
  assert_eq(pts.n, 0)
  assert_eq(pts.dim, 3)
  assert_eq(pts.coords.length(), 0)
  let tree = @kdtree.KdTree::new(pts)
  assert_eq(tree.node_count(), 0)
  assert_eq(tree.depth(), 0)
  let q : FixedArray[Double] = [1.0, 2.0, 3.0]
  assert_eq(tree.knn(q, 2), [])
  assert_eq(tree.within_radius(q, 1.0), [])
  assert_eq(tree.count_within(q, 1.0), 0)
  assert_eq(tree.within_box([0.0, 0.0, 0.0], q), [])
  assert_eq(tree.pairs_within(1.0), [])
  assert_eq(
    batch_error(() => ignore(tree.knn([1.0, 2.0], 1))),
    DimensionMismatch(expected=3, got=2),
  )
}

///|
test "L2 distance handles zero, leading zeros, and clamp boundaries" {
  let l2 = @kdtree.Metric::Euclidean
  assert_eq(l2.distance([0.0, 0.0], [-0.0, 0.0]), 0.0)
  assert_eq(l2.distance([0.0, 0.0], [0.0, 0x1.0p-500]), 0x1.0p-500)
  assert_eq(l2.distance([0.0, 0.0], [0x1.0p-451, 0.0]), 0x1.0p-451)
  assert_eq(l2.distance([0.0, 0.0], [0x1.0p450, 0x1.0p424]), 0x1.0p450)
  assert_true(l2.distance([0.0, 0.0], [0x1.0p450, 0x1.0p425]) > 0x1.0p450)
}

///|
test "Neighbor::compare_to orders by distance then ascending index" {
  let pts = @kdtree.Points::from_rows([[0.0], [1.0], [-1.0], [2.0]])
  let nn = @kdtree.KdTree::new(pts).knn([0.0], 4)
  assert_true(nn[0].compare_to(nn[1]) < 0)
  assert_true(nn[1].compare_to(nn[0]) > 0)
  assert_true(nn[1].compare_to(nn[2]) < 0)
  assert_true(nn[2].compare_to(nn[1]) > 0)
  assert_eq(nn[1].compare_to(nn[1]), 0)
}

///|
test "validation rejects invalid leaf_size, bounds, radii, boxes, and distance_to indices" {
  let pts = @kdtree.Points::from_rows([[0.0, 0.0], [1.0, 2.0]])
  let tree = @kdtree.KdTree::new(pts, leaf_size=1)
  assert_eq(
    batch_error(() => ignore(@kdtree.KdTree::new(pts, leaf_size=-1))),
    BadArgument("leaf_size must be at least 1"),
  )

  let q : FixedArray[Double] = [0.0, 0.0]
  for bad_bound in [0.0, -1.0, @double.neg_infinity, @double.not_a_number] {
    let expected = @kdtree.KdError::BadArgument("upper_bound must be positive")
    assert_eq(
      batch_error(() => ignore(tree.knn(q, 1, upper_bound=bad_bound))),
      expected,
    )
    assert_eq(
      batch_error(() => ignore(tree.knn_with_stats(q, 1, upper_bound=bad_bound))),
      expected,
    )
    assert_eq(
      batch_error(() => ignore(tree.knn_many([], 1, upper_bound=bad_bound))),
      expected,
    )
    assert_eq(
      batch_error(() => ignore(tree.knn_many([q], 1, upper_bound=bad_bound))),
      expected,
    )
  }

  for bad_r in [-1.0, @double.neg_infinity, @double.not_a_number] {
    let expected = @kdtree.KdError::BadArgument("radius must be non-negative")
    assert_eq(batch_error(() => ignore(tree.within_radius(q, bad_r))), expected)
    assert_eq(
      batch_error(() => ignore(tree.within_radius_with_stats(q, bad_r))),
      expected,
    )
    assert_eq(batch_error(() => ignore(tree.radius_many([], bad_r))), expected)
    assert_eq(batch_error(() => ignore(tree.radius_many([q], bad_r))), expected)
    assert_eq(batch_error(() => ignore(tree.pairs_within(bad_r))), expected)
    assert_eq(
      batch_error(() => ignore(tree.pairs_within_with_stats(bad_r))),
      expected,
    )
  }

  assert_eq(
    batch_error(() => ignore(tree.within_radius_with_stats([0.0], 1.0))),
    DimensionMismatch(expected=2, got=1),
  )
  assert_eq(
    batch_error(() => {
      ignore(tree.within_radius_with_stats([0.0, @double.not_a_number], 1.0))
    }),
    NotFinite(point=-1, dim=1),
  )
  assert_eq(
    batch_error(() => ignore(tree.within_box_with_stats([0.0], [1.0, 1.0]))),
    DimensionMismatch(expected=2, got=1),
  )
  assert_eq(
    batch_error(() => {
      ignore(tree.within_box_with_stats([0.0, 0.0], [1.0, @double.infinity]))
    }),
    NotFinite(point=-1, dim=1),
  )
  assert_eq(
    batch_error(() => ignore(tree.within_box([0.0, 2.0], [1.0, 1.0]))),
    BadArgument("box has lo > hi in dimension 1"),
  )
  assert_eq(
    batch_error(() => ignore(@kdtree.brute_box(pts, [0.0, 2.0], [1.0, 1.0]))),
    BadArgument("box has lo > hi in dimension 1"),
  )

  assert_eq(tree.distance_to(1, [0.0, 0.0], metric=Manhattan), 3.0)
  assert_eq(tree.distance_to(1, [0.0, 0.0], metric=Chebyshev), 2.0)
  assert_eq(
    batch_error(() => ignore(tree.distance_to(-1, q))),
    BadArgument("point index -1 is out of range"),
  )
  assert_eq(
    batch_error(() => ignore(tree.distance_to(2, q))),
    BadArgument("point index 2 is out of range"),
  )
  assert_eq(
    batch_error(() => ignore(tree.distance_to(0, [0.0]))),
    DimensionMismatch(expected=2, got=1),
  )
  assert_eq(
    batch_error(() => ignore(tree.distance_to(0, [0.0, @double.not_a_number]))),
    NotFinite(point=-1, dim=1),
  )
}

///|
test "with_stats box and pairs cover empty, full-accept, pruned, and multi-leaf cases" {
  let empty = @kdtree.KdTree::new(@kdtree.Points::from_rows([]))
  let (empty_box, empty_box_stats) = empty.within_box_with_stats([], [])
  assert_eq(empty_box, [])
  assert_eq(empty_box_stats.nodes_visited, 0)
  assert_eq(empty_box_stats.distance_evals, 0)
  let (empty_pairs, empty_pair_stats) = empty.pairs_within_with_stats(1.0)
  assert_eq(empty_pairs, [])
  assert_eq(empty_pair_stats.nodes_visited, 0L)
  assert_eq(empty_pair_stats.distance_evals, 0L)

  let singleton = @kdtree.KdTree::new(@kdtree.Points::from_rows([[1.0, 2.0]]))
  let (single_pairs, single_stats) = singleton.pairs_within_with_stats(0.0)
  assert_eq(single_pairs, [])
  assert_eq(single_stats.nodes_visited, 1L)
  // A singleton leaf box has zero max_distance from its own point, so it is full-accepted.
  assert_eq(single_stats.distance_evals, 0L)

  let pts = @kdtree.Points::from_rows([
    [0.0, 0.0],
    [1.0, 0.0],
    [0.0, 1.0],
    [1.0, 1.0],
    [4.0, 4.0],
    [5.0, 4.0],
  ])
  for leaf_size in [1, 4] {
    let tree = @kdtree.KdTree::new(pts, leaf_size~)
    let (disjoint, disjoint_stats) = tree.within_box_with_stats([10.0, 10.0], [
      11.0, 11.0,
    ])
    assert_eq(disjoint, [])
    assert_eq(disjoint_stats.nodes_visited, 0)
    assert_eq(disjoint_stats.distance_evals, 0)

    let (all_box, all_stats) = tree.within_box_with_stats([0.0, 0.0], [5.0, 4.0])
    assert_eq(all_box, [0, 1, 2, 3, 4, 5])
    assert_eq(all_stats.nodes_visited, 1)
    assert_eq(all_stats.distance_evals, 0)

    let (partial_box, partial_stats) = tree.within_box_with_stats([0.5, 0.0], [
      4.5, 4.0,
    ])
    assert_eq(partial_box, [1, 3, 4])
    assert_true(partial_stats.nodes_visited >= 1)
    assert_eq(partial_stats.distance_evals, 0)

    let (pairs, pair_stats) = tree.pairs_within_with_stats(1.0)
    assert_eq(pairs, [(0, 1), (0, 2), (1, 3), (2, 3), (4, 5)])
    let mut want_nodes = 0L
    let mut want_evals = 0L
    for i in 0..<pts.n {
      let (_, st) = tree.within_radius_with_stats(pts.point(i), 1.0)
      want_nodes += st.nodes_visited.to_int64()
      want_evals += st.distance_evals.to_int64()
    }
    assert_eq(pair_stats.nodes_visited, want_nodes)
    assert_eq(pair_stats.distance_evals, want_evals)
  }
}

///|
test "max-heap candidate order handles ties, sift_up, sift_down, and bounds" {
  let rows : Array[Array[Double]] = []
  for i in 0..<80 {
    let ring = (1 + i / 4).to_double()
    let p = match i % 4 {
      0 => [ring, 0.0]
      1 => [0.0, ring]
      2 => [-ring, 0.0]
      _ => [0.0, -ring]
    }
    rows.push(p)
  }
  let pts = @kdtree.Points::from_rows(rows)
  let metrics : Array[@kdtree.Metric] = [Euclidean, Manhattan, Chebyshev]
  let q : FixedArray[Double] = [0.0, 0.0]
  for leaf_size in [1, 16] {
    let tree = @kdtree.KdTree::new(pts, leaf_size~)
    for metric in metrics {
      for k in [33, 60] {
        let want = @kdtree.brute_knn(pts, q, k, metric~)
        assert_eq(tree.knn(q, k, metric~), want)
        let bounded = tree.knn(q, k, metric~, upper_bound=11.0)
        assert_eq(bounded, want.filter(nb => nb.distance < 11.0))
      }
    }
  }
}

///|
test "periodic max_gap antipode, wrapped coverage, and boxsize matching" {
  let ring = @kdtree.Points::from_rows([[1.0], [2.0], [6.0], [7.0]])
  let ring_tree = @kdtree.KdTree::new(ring, leaf_size=1, boxsize=Uniform(8.0))
  // Distance from [0.0] to any point in [1.0, 7.0] peaks at the antipode (4.0).
  let (all_hits, all_stats) = ring_tree.within_radius_with_stats([0.0], 4.0)
  assert_eq(all_hits, [0, 1, 2, 3])
  assert_eq(all_stats.nodes_visited, 1)
  assert_eq(all_stats.distance_evals, 0)
  assert_eq(ring_tree.count_within([0.0], 4.0), 4)
  assert_eq(ring_tree.within_radius([0.0], 3.5), [0, 1, 2, 3])
  assert_eq(ring_tree.within_radius([0.0], 1.5), [0, 3])
  assert_eq(ring_tree.count_within([0.0], 1.5), 2)

  // Two-tree intervals [5, 7] and [0, 2] span +half (= 4.0) in a_lo - b_hi .. a_hi - b_lo.
  let left = @kdtree.KdTree::new(
    @kdtree.Points::from_rows([[5.0], [6.0], [7.0]]),
    leaf_size=1,
    boxsize=Uniform(8.0),
  )
  let right = @kdtree.KdTree::new(
    @kdtree.Points::from_rows([[0.0], [1.0], [2.0]]),
    leaf_size=1,
    boxsize=Uniform(8.0),
  )
  assert_eq(left.count_neighbors_many(right, [0.0, 1.0, 2.0, 3.0, 4.0]), [
    0L, 1L, 3L, 7L, 9L,
  ])

  // Wrapped periodic box [7.0, 1.0] exercises Inside (both ends), Outside, and Partial subtrees.
  let wrapped_pts = @kdtree.Points::from_rows([
    [0.0],
    [0.25],
    [0.5],
    [1.5],
    [3.0],
    [4.0],
    [6.5],
    [7.25],
    [7.5],
    [7.75],
  ])
  let wrapped_tree = @kdtree.KdTree::new(
    wrapped_pts,
    leaf_size=2,
    boxsize=Uniform(8.0),
  )
  let (box_hits, box_stats) = wrapped_tree.within_box_with_stats([7.0], [1.0])
  assert_eq(box_hits, brute_periodic_box(wrapped_pts, [7.0], [1.0]))
  assert_eq(box_hits, [0, 1, 2, 7, 8, 9])
  assert_eq(box_stats.distance_evals, 0)

  // count_neighbors rejects (None, Some) and allows equivalent Uniform/PerAxis lengths.
  let pts2d = @kdtree.Points::from_rows([[0.25, 0.25], [7.75, 0.25]])
  let cart2d = @kdtree.KdTree::new(pts2d)
  let uni2d = @kdtree.KdTree::new(pts2d, boxsize=Uniform(8.0))
  let per2d = @kdtree.KdTree::new(pts2d, boxsize=PerAxis([8.0, 8.0]))
  assert_eq(
    batch_error(() => ignore(cart2d.count_neighbors(uni2d, 1.0))),
    BadArgument("trees must use matching boxsize for count_neighbors"),
  )
  assert_eq(
    batch_error(() => ignore(cart2d.count_neighbors_many(uni2d, []))),
    BadArgument("trees must use matching boxsize for count_neighbors"),
  )
  assert_eq(uni2d.count_neighbors(per2d, 0.5), 4L)
  assert_eq(per2d.count_neighbors_many(uni2d, [0.0, 0.5]), [2L, 4L])

  let empty2d = @kdtree.Points::from_rows([], empty_dim=2)
  assert_eq(
    batch_error(() => ignore(@kdtree.KdTree::new(empty2d, boxsize=Uniform(0.0)))),
    BadArgument("boxsize must be positive and finite"),
  )
  assert_eq(
    batch_error(() => {
      ignore(@kdtree.KdTree::new(empty2d, boxsize=PerAxis([8.0])))
    }),
    DimensionMismatch(expected=2, got=1),
  )
}
