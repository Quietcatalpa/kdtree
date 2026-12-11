///|
fn brute_neighbor_count(
  points : @kdtree.Points,
  other : @kdtree.Points,
  r : Double,
  metric : @kdtree.Metric,
) -> Int64 raise @kdtree.KdError {
  let mut count = 0L
  for i in 0..<points.n {
    count += @kdtree.brute_radius(other, points.point(i), r, metric~)
      .length()
      .to_int64()
  }
  count
}

///|
test "neighbor counts equal exhaustive searches on seeded cross- and self-joins" {
  let rng = { s: 20261217UL, }
  let metrics : Array[@kdtree.Metric] = [Euclidean, Manhattan, Chebyshev]
  let radii = [0.0, 1.0, 2.0, 3.0, 6.5, @double.infinity]
  for trial in 0..<24 {
    let dim = 1 + trial % 5
    let grid = trial % 2 == 0
    let points = random_points(rng, 1 + trial, dim, grid)
    let other = random_points(rng, 25 - trial, dim, grid)
    for (left_size, right_size) in [(1, 4), (5, 2), (32, 32)] {
      let tree = @kdtree.KdTree::new(points, leaf_size=left_size)
      let right = @kdtree.KdTree::new(other, leaf_size=right_size)
      for metric in metrics {
        let expected = radii.map(r => {
          brute_neighbor_count(points, other, r, metric)
        })
        let self_expected = radii.map(r => {
          brute_neighbor_count(points, points, r, metric)
        })
        assert_eq(tree.count_neighbors_many(right, radii, metric~), expected)
        assert_eq(right.count_neighbors_many(tree, radii, metric~), expected)
        assert_eq(
          tree.count_neighbors_many(tree, radii, metric~),
          self_expected,
        )
        for i, r in radii {
          assert_eq(tree.count_neighbors(right, r, metric~), expected[i])
        }
      }
    }
  }
}

///|
test "neighbor counts preserve radius order and include repeated radii" {
  let points = @kdtree.Points::from_rows([[0.0], [0.0], [2.0]])
  let tree = @kdtree.KdTree::new(points, leaf_size=1)
  let radii = [2.0, -0.0, 1.0, 2.0, 0.0, @double.infinity]
  assert_eq(tree.count_neighbors_many(tree, radii), [9L, 5L, 5L, 9L, 5L, 9L])
  assert_eq(radii, [2.0, -0.0, 1.0, 2.0, 0.0, @double.infinity])
}

///|
test "neighbor counts handle empty trees, empty radius arrays and zero dimensions" {
  let empty = @kdtree.KdTree::new(@kdtree.Points::from_rows([]))
  let tree = @kdtree.KdTree::new(@kdtree.Points::from_rows([[1.0]]))
  let zero_dim = @kdtree.KdTree::new(@kdtree.Points::from_rows([[], []]))
  assert_eq(empty.count_neighbors(tree, 0.0), 0L)
  assert_eq(tree.count_neighbors_many(empty, [0.0, @double.infinity]), [0L, 0L])
  assert_eq(empty.count_neighbors(empty, @double.infinity), 0L)
  assert_eq(tree.count_neighbors_many(tree, []), [])
  assert_eq(empty.count_neighbors_many(empty, []), [])
  assert_eq(zero_dim.count_neighbors(zero_dim, 0.0), 4L)
}

///|
test "neighbor counts report invalid radii and incompatible dimensions" {
  let left = @kdtree.KdTree::new(@kdtree.Points::from_rows([[1.0]]))
  let right = @kdtree.KdTree::new(@kdtree.Points::from_rows([[1.0, 0.0]]))
  let empty = @kdtree.KdTree::new(@kdtree.Points::from_rows([]))
  let dim_error = @kdtree.KdError::DimensionMismatch(expected=1, got=2)
  assert_eq(
    batch_error(() => ignore(left.count_neighbors(right, 1.0))),
    dim_error,
  )
  assert_eq(
    batch_error(() => ignore(left.count_neighbors_many(right, []))),
    dim_error,
  )
  for r in [-1.0, @double.neg_infinity, @double.not_a_number] {
    let radius_error = @kdtree.KdError::BadArgument(
      "radius must be non-negative",
    )
    assert_eq(
      batch_error(() => ignore(left.count_neighbors(left, r))),
      radius_error,
    )
    assert_eq(
      batch_error(() => ignore(empty.count_neighbors_many(left, [0.0, r]))),
      radius_error,
    )
  }
}

///|
test "neighbor counts can accept or reject a block of billions of pairs" {
  let n = 50000
  let points = @kdtree.Points::from_rows(
    Array::makei(n, i => [if i < n / 2 { 0.0 } else { 8.0 }]),
  )
  let other = @kdtree.Points::from_rows(Array::make(n, [16.0]))
  let tree = @kdtree.KdTree::new(points)
  let right = @kdtree.KdTree::new(other)
  let all_pairs = n.to_int64() * n.to_int64()
  assert_eq(tree.count_neighbors(tree, 0.0), all_pairs / 2L)
  assert_eq(tree.count_neighbors(tree, 8.0), all_pairs)
  assert_eq(tree.count_neighbors(right, 7.0), 0L)
  assert_eq(tree.count_neighbors_many(right, [7.0, 8.0, 9.0, 16.0]), [
    0L,
    all_pairs / 2L,
    all_pairs / 2L,
    all_pairs,
  ])
}

///|
test "neighbor counts use the library's distance at extreme scales" {
  let points = @kdtree.Points::from_rows([
    [-1.5e308, 0.0],
    [-0.0, 0.0],
    [1.0e-200, 1.0e-200],
  ])
  let other = @kdtree.Points::from_rows([
    [1.5e308, 0.0],
    [0.0, -0.0],
    [-1.0e-200, 0.0],
  ])
  let metrics : Array[@kdtree.Metric] = [Euclidean, Manhattan, Chebyshev]
  let radii = [0.0, 1.0e-200, 2.0e-200, 1.5e308, @double.infinity]
  for leaf_size in [1, 4] {
    let tree = @kdtree.KdTree::new(points, leaf_size~)
    let right = @kdtree.KdTree::new(other, leaf_size~)
    for metric in metrics {
      let expected = radii.map(r => {
        brute_neighbor_count(points, other, r, metric)
      })
      assert_eq(tree.count_neighbors_many(right, radii, metric~), expected)
    }
  }
}
