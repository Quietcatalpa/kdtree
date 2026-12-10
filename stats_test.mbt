///|
test "the tree looks at a small fraction of the points" {
  let rng = { s: 11UL, }
  let n = 20000
  let pts = random_points(rng, n, 2, false)
  let tree = @kdtree.KdTree::new(pts)
  let mut evals = 0
  let mut nodes = 0
  let queries = 200
  for _q in 0..<queries {
    let q : FixedArray[Double] = [
      rng.next() * 10.0 - 5.0,
      rng.next() * 10.0 - 5.0,
    ]
    let (nn, st) = tree.knn_with_stats(q, 5)
    assert_eq(nn.length(), 5)
    evals = evals + st.distance_evals
    nodes = nodes + st.nodes_visited
  }
  let avg = evals.to_double() / queries.to_double()
  // brute force would compute 20000 distances per query
  assert_true(avg < 200.0, msg="average distance evaluations \{avg}")
  assert_true(nodes > 0)
}

///|
test "higher dimensions need more work (curse of dimensionality)" {
  let rng = { s: 12UL, }
  let n = 5000
  let low = @kdtree.KdTree::new(random_points(rng, n, 2, false))
  let high = @kdtree.KdTree::new(random_points(rng, n, 8, false))
  let mut e_low = 0
  let mut e_high = 0
  for _q in 0..<50 {
    let q2 = FixedArray::makei(2, _ => rng.next() * 10.0 - 5.0)
    let q8 = FixedArray::makei(8, _ => rng.next() * 10.0 - 5.0)
    e_low = e_low + low.knn_with_stats(q2, 5).1.distance_evals
    e_high = e_high + high.knn_with_stats(q8, 5).1.distance_evals
  }
  assert_true(e_high > 5 * e_low)
}
