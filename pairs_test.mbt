///|
test "pairs_within on a unit square" {
  let pts = @kdtree.Points::from_rows([
    [0.0, 0.0],
    [1.0, 0.0],
    [0.0, 1.0],
    [1.0, 1.0],
    [3.0, 3.0],
  ])
  let tree = @kdtree.KdTree::new(pts)
  debug_inspect(
    tree.pairs_within(1.0),
    content=(
      #|[(0, 1), (0, 2), (1, 3), (2, 3)]
    ),
  )
  debug_inspect(
    tree.pairs_within(1.0, metric=Chebyshev),
    content=(
      #|[(0, 1), (0, 2), (0, 3), (1, 2), (1, 3), (2, 3)]
    ),
  )
  inspect(tree.count_within([0.5, 0.5], 1.0), content="4")
}

///|
test "pairs_within equals a double loop" {
  let rng = { s: 5UL, }
  for trial in 0..<15 {
    let n = 2 + trial * 11
    let pts = random_points(rng, n, 2, trial % 2 == 0)
    let tree = @kdtree.KdTree::new(pts, leaf_size=4)
    let r = if trial % 2 == 0 { 1.0 } else { 0.8 }
    let want : Array[(Int32, Int32)] = []
    for i in 0..<n {
      for j in (i + 1)..<n {
        if @kdtree.Metric::Euclidean.distance(pts.point(i), pts.point(j)) <= r {
          want.push((i, j))
        }
      }
    }
    assert_eq(tree.pairs_within(r), want)
  }
}
