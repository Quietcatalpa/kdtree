///|
test "L2 bounds compare the same rounded distances returned by knn" {
  let points = @kdtree.Points::from_rows([
    [1.0, 1.0, 0.0],
    [0.0, 0.0, 0.0],
    [-1.0, -1.0, 0.0],
    [1.0, 1.0, 1.0],
  ])
  let q : FixedArray[Double] = [0.0, 0.0, 0.0]
  // sqrt(2) rounds up, so squaring that bound gives a value larger than 2.
  let bound = 2.0.sqrt()
  for leaf_size in [1, 4] {
    let tree = @kdtree.KdTree::new(points, leaf_size~)
    let all = tree.knn(q, 4)
    assert_eq(all.map(nb => nb.index), [1, 0, 2, 3])
    assert_eq(all.map(nb => nb.distance), [0.0, bound, bound, 3.0.sqrt()])
    assert_eq(tree.knn(q, 4, upper_bound=bound), [all[0]])
    assert_eq(tree.within_radius(q, bound), [0, 1, 2])
    // sqrt(3) rounds down, and the rounded distance is still on the boundary.
    assert_eq(tree.within_radius(q, 3.0.sqrt()), [0, 1, 2, 3])
  }
}

///|
test "k-NN breaks ties in rounded distances by index across leaves" {
  let points = @kdtree.Points::from_rows([[1.0, 0x1.0p-26], [1.0, 0.0]])
  let q : FixedArray[Double] = [0.0, 0.0]
  let reference = @kdtree.brute_knn(points, q, 2)
  assert_eq(reference.map(nb => nb.distance), [1.0, 1.0])
  for leaf_size in [1, 4] {
    let tree = @kdtree.KdTree::new(points, leaf_size~)
    assert_eq(tree.knn(q, 2).map(nb => nb.index), [0, 1])
    assert_eq(tree.knn(q, 1), [reference[0]])
    assert_eq(tree.knn(q, 2, upper_bound=1.0), [])
    assert_eq(tree.within_radius(q, 1.0), [0, 1])
  }
}

///|
test "L2 handles finite large norms and distances beyond Double range" {
  let metric = @kdtree.Metric::Euclidean
  let q : FixedArray[Double] = [0.0, 0.0]
  let points = @kdtree.Points::from_rows([
    [1.0e200, 0.0],
    [1.0e308, 1.0e308],
    [1.5e308, 1.5e308],
    [0.0, 0.0],
  ])
  assert_eq(metric.distance(q, points.point(0)), 1.0e200)
  let diagonal = metric.distance(q, points.point(1))
  assert_true(diagonal > 1.4e308 && diagonal < 1.5e308)
  assert_eq(metric.distance(q, points.point(2)), @double.infinity)
  assert_eq(metric.distance([-1.0e308], [1.0e308]), @double.infinity)
  let nearest = @kdtree.brute_knn(points, q, 4)
  assert_eq(nearest.map(nb => nb.index), [3, 0, 1, 2])
  assert_eq(nearest.map(nb => nb.distance), [
    0.0, 1.0e200, diagonal, @double.infinity,
  ])
  for leaf_size in [1, 4] {
    let tree = @kdtree.KdTree::new(points, leaf_size~)
    assert_eq(tree.knn(q, 4), nearest)
    assert_eq(tree.knn(q, 4, upper_bound=1.0e199).map(nb => nb.index), [3])
    assert_eq(tree.within_radius(q, 1.0e199), [3])
    assert_eq(tree.within_radius(q, 1.0e200), [0, 3])
    assert_eq(tree.within_radius(q, diagonal), [0, 1, 3])
    assert_eq(tree.within_radius(q, @double.infinity), [0, 1, 2, 3])
    for r in [1.0e199, 1.0e200, diagonal, @double.infinity] {
      assert_eq(tree.within_radius(q, r), @kdtree.brute_radius(points, q, r))
      assert_eq(tree.pairs_within(r), exhaustive_pairs(points, r, metric))
    }
  }
}

///|
test "unbounded k-NN includes overflow ties while finite bounds exclude them" {
  let points = @kdtree.Points::from_rows([
    [1.5e308],
    [1.0e308],
    [0.0],
    [1.1e308],
    [-1.0e308],
  ])
  let singleton = @kdtree.Points::from_rows([[1.0e308]])
  let q : FixedArray[Double] = [-1.0e308]
  let inf = @double.infinity
  let metrics : Array[@kdtree.Metric] = [Euclidean, Manhattan, Chebyshev]
  for metric in metrics {
    let nearest = @kdtree.brute_knn(points, q, 9, metric~)
    assert_eq(nearest.map(nb => nb.index), [4, 2, 0, 1, 3])
    assert_eq(nearest.map(nb => nb.distance), [0.0, 1.0e308, inf, inf, inf])
    let single = @kdtree.KdTree::new(singleton)
    assert_eq(
      single.knn(q, 1, metric~),
      @kdtree.brute_knn(singleton, q, 1, metric~),
    )
    assert_eq(single.knn(q, 1, metric~).map(nb => nb.distance), [inf])
    for leaf_size in [1, 2, 32] {
      let tree = @kdtree.KdTree::new(points, leaf_size~)
      for k in [1, 3, 9] {
        let expected = @kdtree.brute_knn(points, q, k, metric~)
        assert_eq(tree.knn(q, k, metric~), expected)
        assert_eq(tree.knn_many([q], k, metric~), [expected])
        assert_eq(
          tree.knn_with_stats(q, k, metric~, upper_bound=inf).0,
          expected,
        )
        let upper_bound = @double.max_value
        assert_eq(
          tree.knn(q, k, metric~, upper_bound~),
          expected.filter(nb => nb.distance < upper_bound),
        )
      }
      for r in [@double.max_value, inf] {
        assert_eq(
          tree.within_radius(q, r, metric~),
          @kdtree.brute_radius(points, q, r, metric~),
        )
        assert_eq(
          tree.pairs_within(r, metric~),
          exhaustive_pairs(points, r, metric),
        )
      }
    }
  }
}

///|
test "L2 preserves positive radii and bounds down to the smallest Double" {
  let tiny = 0x1.0p-1074
  let q : FixedArray[Double] = [0.0]
  let points = @kdtree.Points::from_rows([
    [0.0],
    [tiny],
    [2.0 * tiny],
    [1.0e-180],
  ])
  assert_eq(@kdtree.Metric::Euclidean.distance(q, points.point(1)), tiny)
  let nearest = @kdtree.brute_knn(points, q, 4)
  let metric = @kdtree.Metric::Euclidean
  for leaf_size in [1, 4] {
    let tree = @kdtree.KdTree::new(points, leaf_size~)
    assert_eq(tree.knn(q, 4), nearest)
    assert_eq(tree.within_radius(q, 0.0), [0])
    assert_eq(tree.within_radius(q, tiny), [0, 1])
    assert_eq(tree.within_radius(q, 1.0e-200), [0, 1, 2])
    assert_eq(tree.knn(q, 4, upper_bound=tiny).map(nb => nb.index), [0])
    assert_eq(tree.knn(q, 4, upper_bound=1.0e-200).map(nb => nb.distance), [
      0.0,
      tiny,
      2.0 * tiny,
    ])
    for r in [0.0, tiny, 1.0e-200] {
      assert_eq(tree.within_radius(q, r), @kdtree.brute_radius(points, q, r))
      assert_eq(tree.pairs_within(r), exhaustive_pairs(points, r, metric))
    }
  }
}

///|
fn exhaustive_pairs(
  points : @kdtree.Points,
  r : Double,
  metric : @kdtree.Metric,
) -> Array[(Int32, Int32)] raise @kdtree.KdError {
  let pairs = []
  for i in 0..<points.n {
    for j in @kdtree.brute_radius(points, points.point(i), r, metric~) {
      if i < j {
        pairs.push((i, j))
      }
    }
  }
  pairs
}

///|
test "seeded queries at four distance scales agree with exhaustive search" {
  let rng = { s: 177913UL, }
  let scales = [0x1.0p-650, 1.0, 0x1.0p650, 0x1.0p1021]
  let metrics : Array[@kdtree.Metric] = [Euclidean, Manhattan, Chebyshev]
  for trial in 0..<(6 * scales.length()) {
    let dim = 1 + trial % 5
    let grid = trial / scales.length() % 2 == 0
    let scale = scales[trial % scales.length()]
    let sample = random_points(rng, 12 + trial, dim, grid)
    let points = @kdtree.Points::from_rows(
      Array::makei(sample.n + 2, i => {
        Array::makei(dim, j => sample.at(i % sample.n, j) * scale)
      }),
    )
    let random_query = FixedArray::makei(dim, _ => {
      let v = rng.next()
      (if grid { (v * 5.0).floor() } else { v * 10.0 - 5.0 }) * scale
    })
    let queries = [points.point(0), points.point(1), random_query]
    // Include the overflowing tail as well as the closest points.
    let k = if scale == 0x1.0p1021 { points.n + 1 } else { 5 }
    for leaf_size in [1, 4, 32] {
      let tree = @kdtree.KdTree::new(points, leaf_size~)
      for metric in metrics {
        let r = 0.25 * scale
        let msg = "trial \{trial}, leaf size \{leaf_size}"
        assert_eq(
          tree.pairs_within(r, metric~),
          exhaustive_pairs(points, r, metric),
          msg~,
        )
        for q in queries {
          let nearest = @kdtree.brute_knn(points, q, k, metric~)
          let boundary = nearest[4].distance
          // Duplicates can make the fifth distance zero on a small grid.
          let bound = if boundary == 0.0 || boundary.is_inf() {
            r
          } else {
            boundary
          }
          for upper_bound in [r, bound, @double.infinity] {
            let expected = if upper_bound.is_inf() {
              nearest
            } else {
              nearest.filter(nb => nb.distance < upper_bound)
            }
            assert_eq(tree.knn(q, k, metric~, upper_bound~), expected, msg~)
          }
          for r in [0.0, r, boundary] {
            assert_eq(
              tree.within_radius(q, r, metric~),
              @kdtree.brute_radius(points, q, r, metric~),
              msg~,
            )
          }
        }
      }
    }
  }
}
