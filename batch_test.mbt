///|
test "batch queries equal single queries and brute force" {
  let rng = { s: 4225UL, }
  let metrics = [
    @kdtree.Metric::Euclidean,
    @kdtree.Metric::Manhattan,
    @kdtree.Metric::Chebyshev,
  ]
  let leaf_sizes = [1, 4, 8, 16]
  for trial in 0..<48 {
    let n = 1 + trial * 13 % 211
    let dim = 1 + trial % 5
    let grid = trial / 4 % 2 == 0
    let pts = random_points(rng, n, dim, grid)
    let tree = @kdtree.KdTree::new(pts, leaf_size=leaf_sizes[trial % 4])
    let queries = Array::makei(6, _ => {
      FixedArray::makei(dim, _ => {
        let v = rng.next()
        if grid {
          (v * 6.0).floor()
        } else {
          v * 12.0 - 6.0
        }
      })
    })
    let r = if grid { (rng.next() * 4.0).floor() } else { rng.next() * 4.0 }
    let upper_bound = if trial % 3 == 0 { @double.infinity } else { 2.0 }
    for metric in metrics {
      for k in [1, 5, 17] {
        let got = tree.knn_many(queries, k, metric~, upper_bound~)
        assert_eq(got.length(), queries.length())
        for i, q in queries {
          let want = @kdtree.brute_knn(pts, q, k, metric~).filter(nb => {
            nb.distance < upper_bound
          })
          assert_eq(got[i], want, msg="trial \{trial}, query \{i}, k=\{k}")
          assert_eq(got[i], tree.knn(q, k, metric~, upper_bound~))
        }
      }
      let got = tree.radius_many(queries, r, metric~)
      assert_eq(got.length(), queries.length())
      for i, q in queries {
        assert_eq(
          got[i],
          @kdtree.brute_radius(pts, q, r, metric~),
          msg="trial \{trial}, query \{i}",
        )
        assert_eq(got[i], tree.within_radius(q, r, metric~))
      }
    }
  }
}

///|
test "batch query order, ties, boundaries and empty results" {
  let pts = @kdtree.Points::from_rows([[0.0], [1.0], [-1.0], [0.0]])
  let tree = @kdtree.KdTree::new(pts, leaf_size=1)
  let queries : Array[FixedArray[Double]] = [[0.0], [9.0], [0.0]]
  let unbounded = tree.knn_many(queries, 7)
  assert_eq(unbounded.map(row => row.map(nb => nb.index)), [
    [0, 3, 1, 2],
    [1, 0, 3, 2],
    [0, 3, 1, 2],
  ])
  let bounded = tree.knn_many(queries, 7, upper_bound=1.0)
  assert_eq(bounded.map(row => row.map(nb => nb.index)), [[0, 3], [], [0, 3]])
  assert_eq(tree.radius_many(queries, 1.0), [[0, 1, 2, 3], [], [0, 1, 2, 3]])
  assert_eq(tree.radius_many(queries, 0.0), [[0, 3], [], [0, 3]])
  assert_eq(tree.knn_many([], 1), [])
  assert_eq(tree.radius_many([], 0.0), [])

  let empty = @kdtree.KdTree::new(@kdtree.Points::from_rows([]))
  assert_eq(empty.knn_many([[], []], 3), [[], []])
  assert_eq(empty.radius_many([[], []], 0.0), [[], []])
}

///|
fn batch_error(
  f : () -> Unit raise @kdtree.KdError,
) -> @kdtree.KdError raise Error {
  f() catch {
    err => return err
  }
  fail("expected a query error")
}

///|
test "batch queries validate arguments and every row" {
  let tree = @kdtree.KdTree::new(@kdtree.Points::from_rows([[0.0, 0.0]]))
  let wrong_dim : Array[FixedArray[Double]] = [[0.0, 0.0], [1.0]]
  let nan_row : Array[FixedArray[Double]] = [
    [0.0, 0.0],
    [1.0, @double.not_a_number],
  ]
  assert_eq(
    batch_error(() => ignore(tree.knn_many(wrong_dim, 1))),
    DimensionMismatch(expected=2, got=1),
  )
  assert_eq(
    batch_error(() => ignore(tree.radius_many(wrong_dim, 1.0))),
    DimensionMismatch(expected=2, got=1),
  )
  assert_eq(
    batch_error(() => ignore(tree.knn_many(nan_row, 1))),
    NotFinite(point=-1, dim=1),
  )
  assert_eq(
    batch_error(() => ignore(tree.radius_many(nan_row, 1.0))),
    NotFinite(point=-1, dim=1),
  )
  assert_eq(
    batch_error(() => ignore(tree.knn_many([], 0))),
    BadArgument("k must be at least 1, got 0"),
  )
  assert_eq(
    batch_error(() => ignore(tree.knn_many([], 1, upper_bound=0.0))),
    BadArgument("upper_bound must be positive"),
  )
  assert_eq(
    batch_error(() => ignore(tree.radius_many([], -1.0))),
    BadArgument("radius must be non-negative"),
  )
}
