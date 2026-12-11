///|
priv struct Rng {
  mut s : UInt64
}

///|
fn Rng::next(self : Rng) -> Double {
  self.s = self.s * 6364136223846793005UL + 1442695040888963407UL
  (self.s >> 11).to_double() / 9007199254740992.0
}

///|
/// Random points; with `grid` the coordinates are small integers, which
/// produces many exact ties and duplicate points.
fn random_points(
  rng : Rng,
  n : Int32,
  dim : Int32,
  grid : Bool,
) -> @kdtree.Points raise {
  @kdtree.Points::from_rows(
    Array::makei(n, _ => {
      Array::makei(dim, _ => {
        let v = rng.next()
        if grid {
          (v * 5.0).floor()
        } else {
          v * 10.0 - 5.0
        }
      })
    }),
  )
}

///|
test "tree k-NN equals brute force on random and tie-heavy data" {
  let rng = { s: 2026UL, }
  let metrics = [
    @kdtree.Metric::Euclidean,
    @kdtree.Metric::Manhattan,
    @kdtree.Metric::Chebyshev,
  ]
  let mut checked = 0
  for trial in 0..<60 {
    let n = 1 + trial * 7 % 211
    let dim = 1 + trial % 4
    let grid = trial % 3 == 0
    let pts = random_points(rng, n, dim, grid)
    let tree = @kdtree.KdTree::new(pts, leaf_size=1 + trial % 5 * 4)
    for _q in 0..<5 {
      let q = FixedArray::makei(dim, _ => {
        if grid {
          (rng.next() * 6.0).floor() - 0.5
        } else {
          rng.next() * 12.0 - 6.0
        }
      })
      for metric in metrics {
        for k in [1, 3, 10] {
          let got = tree.knn(q, k, metric~)
          let want = @kdtree.brute_knn(pts, q, k, metric~)
          assert_eq(got, want, msg="trial \{trial} k \{k}")
          checked = checked + 1
        }
      }
    }
  }
  assert_true(checked > 2000)
}

///|
test "upper bound is strict" {
  let pts = @kdtree.Points::from_rows([
    [0.0, 0.0],
    [1.0, 0.0],
    [0.0, 1.0],
    [3.0, 3.0],
  ])
  let tree = @kdtree.KdTree::new(pts)
  let r = tree.knn([0.0, 0.0], 3, upper_bound=1.0)
  debug_inspect(
    r.map(x => x.index),
    content=(
      #|[0]
    ),
  )
  let r2 = tree.knn([0.0, 0.0], 3, upper_bound=1.0000001)
  debug_inspect(
    r2.map(x => x.index),
    content=(
      #|[0, 1, 2]
    ),
  )
}

///|
test "tree shape" {
  let rng = { s: 7UL, }
  let pts = random_points(rng, 1000, 2, false)
  let tree = @kdtree.KdTree::new(pts, leaf_size=16)
  // sliding midpoint keeps the tree shallow on uniform data
  assert_true(tree.depth() <= 14)
  assert_true(tree.node_count() >= 2 * (1000 / 16) - 1)
  // identical points stay in one leaf
  let same_pts = @kdtree.Points::from_rows(Array::make(50, [1.0, 2.0]))
  let t2 = @kdtree.KdTree::new(same_pts, leaf_size=4)
  inspect(t2.node_count(), content="1")
  inspect(t2.knn([1.0, 2.0], 2).map(x => x.index).length(), content="2")
}

///|
test "argument errors" {
  let pts = @kdtree.Points::from_rows([[0.0, 0.0]])
  let tree = @kdtree.KdTree::new(pts)
  let r = try {
    ignore(tree.knn([0.0, 0.0], 1, upper_bound=0.0))
    "ok"
  } catch {
    BadArgument(_) => "BadArgument"
    _ => "other"
  }
  inspect(r, content="BadArgument")
  let r2 = try {
    ignore(@kdtree.KdTree::new(pts, leaf_size=0))
    "ok"
  } catch {
    BadArgument(_) => "BadArgument"
    _ => "other"
  }
  inspect(r2, content="BadArgument")

  let wrong_dim : FixedArray[Double] = [0.0]
  let dimension_error = @kdtree.KdError::DimensionMismatch(expected=2, got=1)
  assert_eq(batch_error(() => ignore(tree.knn(wrong_dim, 0))), dimension_error)
  assert_eq(
    batch_error(() => ignore(tree.knn(wrong_dim, 1, upper_bound=0.0))),
    dimension_error,
  )
  assert_eq(
    batch_error(() => ignore(@kdtree.brute_knn(pts, wrong_dim, 0))),
    dimension_error,
  )
  assert_eq(
    batch_error(() => ignore(tree.knn([0.0, 0.0], 0, upper_bound=0.0))),
    BadArgument("k must be at least 1, got 0"),
  )

  let nan = @double.not_a_number
  let nonfinite_corner = @kdtree.KdError::NotFinite(point=-1, dim=1)
  let boxes : Array[(FixedArray[Double], FixedArray[Double], @kdtree.KdError)] = [
    ([1.0, nan], wrong_dim, nonfinite_corner),
    ([1.0, 0.0], [0.0, nan], nonfinite_corner),
    ([1.0, 0.0], wrong_dim, dimension_error),
    ([1.0, 1.0], [0.0, 0.0], BadArgument("box has lo > hi in dimension 0")),
  ]
  for (lo, hi, expected) in boxes {
    assert_eq(batch_error(() => ignore(tree.within_box(lo, hi))), expected)
    assert_eq(
      batch_error(() => ignore(@kdtree.brute_box(pts, lo, hi))),
      expected,
    )
  }
}

///|
test "build and query 100000 collinear points" {
  let points = @kdtree.Points::from_rows(
    Array::makei(100_000, i => [i.to_double(), 7.0]),
  )
  let tree = @kdtree.KdTree::new(points, leaf_size=1)
  assert_eq(tree.node_count(), 199_999)
  let q : FixedArray[Double] = [50_000.0, 7.0]
  assert_eq(tree.knn(q, 3).map(nb => (nb.index, nb.distance)), [
    (50_000, 0.0),
    (49_999, 1.0),
    (50_001, 1.0),
  ])
  assert_eq(tree.within_radius(q, 1.0), [49_999, 50_000, 50_001])
  assert_eq(tree.within_box([49_999.0, 7.0], [50_001.0, 7.0]), [
    49_999, 50_000, 50_001,
  ])
}

///|
test "build and query 100000 coincident points" {
  let points = @kdtree.Points::from_rows(Array::make(100_000, [1.0, 2.0]))
  let tree = @kdtree.KdTree::new(points, leaf_size=1)
  assert_eq(tree.node_count(), 1)
  assert_eq(tree.depth(), 1)
  assert_eq(tree.knn([1.0, 2.0], 3).map(nb => (nb.index, nb.distance)), [
    (0, 0.0),
    (1, 0.0),
    (2, 0.0),
  ])
  assert_eq(tree.count_within([1.0, 2.0], 0.0), 100_000)
}

///|
test "build and traverse a tree with 1000 levels" {
  // Quadrupling the coordinate puts only the largest point to the right
  // of every cut. The smallest coordinate is reached along the spine.
  let mut coordinate = 1.0e-300
  let points = @kdtree.Points::from_rows(
    Array::makei(1000, _ => {
      let row = [coordinate]
      coordinate = coordinate * 4.0
      row
    }),
  )
  let tree = @kdtree.KdTree::new(points, leaf_size=1)
  assert_eq(tree.depth(), 1000)
  assert_eq(tree.node_count(), 1999)
  let q : FixedArray[Double] = [0.0]
  let metric = @kdtree.Metric::Chebyshev
  let (got, stats) = tree.knn_with_stats(q, 3, metric~)
  assert_eq(got, @kdtree.brute_knn(points, q, 3, metric~))
  assert_eq(stats.nodes_visited, 1002)
  assert_eq(stats.distance_evals, 3)
  assert_eq(tree.within_radius(q, 1.0e-300, metric~), [0])
  assert_eq(tree.within_box(q, [1.0e-300]), [0])
}
