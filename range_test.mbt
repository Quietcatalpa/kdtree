///|
test "radius and box queries equal brute force" {
  let rng = { s: 99UL, }
  let metrics = [
    @kdtree.Metric::Euclidean,
    @kdtree.Metric::Manhattan,
    @kdtree.Metric::Chebyshev,
  ]
  let mut checked = 0
  for trial in 0..<50 {
    let n = 1 + trial * 13 % 307
    let dim = 1 + trial % 3
    let grid = trial % 2 == 0
    let pts = random_points(rng, n, dim, grid)
    let tree = @kdtree.KdTree::new(pts, leaf_size=1 + trial % 4 * 5)
    for _q in 0..<6 {
      let q = FixedArray::makei(dim, _ => {
        if grid {
          (rng.next() * 5.0).floor()
        } else {
          rng.next() * 10.0 - 5.0
        }
      })
      // integer radii on the grid hit the boundary exactly
      let r = if grid { (rng.next() * 3.0).floor() } else { rng.next() * 4.0 }
      for metric in metrics {
        assert_eq(
          tree.within_radius(q, r, metric~),
          @kdtree.brute_radius(pts, q, r, metric~),
        )
        checked = checked + 1
      }
      let a = FixedArray::makei(dim, j => q[j] - rng.next() * 2.0)
      let b = FixedArray::makei(dim, j => q[j] + rng.next() * 2.0)
      assert_eq(tree.within_box(a, b), @kdtree.brute_box(pts, a, b))
      checked = checked + 1
    }
  }
  assert_true(checked >= 1200)
}

///|
test "range query edge cases" {
  let pts = @kdtree.Points::from_rows([
    [0.0, 0.0],
    [1.0, 0.0],
    [0.0, 1.0],
    [1.0, 1.0],
  ])
  let tree = @kdtree.KdTree::new(pts, leaf_size=1)
  debug_inspect(
    tree.within_radius([0.0, 0.0], 0.0),
    content=(
      #|[0]
    ),
  )
  debug_inspect(
    tree.within_radius([0.0, 0.0], 100.0),
    content=(
      #|[0, 1, 2, 3]
    ),
  )
  debug_inspect(
    tree.within_box([0.0, 0.0], [0.0, 0.0]),
    content=(
      #|[0]
    ),
  )
  debug_inspect(
    tree.within_box([5.0, 5.0], [6.0, 6.0]),
    content=(
      #|[]
    ),
  )
  let r = try {
    ignore(tree.within_radius([0.0, 0.0], -1.0))
    "ok"
  } catch {
    BadArgument(_) => "BadArgument"
    _ => "other"
  }
  inspect(r, content="BadArgument")
}
