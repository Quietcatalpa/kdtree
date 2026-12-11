///|
fn brute_wrap(
  q : FixedArray[Double],
  lengths : FixedArray[Double],
) -> FixedArray[Double] {
  FixedArray::makei(q.length(), j => {
    let length = lengths[j]
    let x = q[j]
    if x >= 0.0 && x < length {
      x
    } else {
      let rem = x % length
      if rem < 0.0 {
        let wrapped = rem + length
        if wrapped == length {
          0.0
        } else {
          wrapped
        }
      } else {
        rem
      }
    }
  })
}

///|
fn brute_periodic_distance(
  a : FixedArray[Double],
  b : FixedArray[Double],
  lengths : FixedArray[Double],
  metric : @kdtree.Metric,
) -> Double {
  let zeros = FixedArray::make(lengths.length(), 0.0)
  let deltas = FixedArray::makei(lengths.length(), j => {
    let lo = Double::min(a[j], b[j])
    let hi = Double::max(a[j], b[j])
    Double::min(hi - lo, lo + (lengths[j] - hi))
  })
  metric.distance(zeros, deltas)
}

///|
fn brute_periodic_knn(
  points : @kdtree.Points,
  q : FixedArray[Double],
  k : Int32,
  lengths : FixedArray[Double],
  metric : @kdtree.Metric,
  upper_bound : Double,
) -> Array[(Int32, Double)] {
  let wq = brute_wrap(q, lengths)
  let all : Array[(Int32, Double)] = []
  for i in 0..<points.n {
    let d = brute_periodic_distance(points.point(i), wq, lengths, metric)
    if upper_bound.is_inf() || d < upper_bound {
      all.push((i, d))
    }
  }
  all.sort_by((a, b) => {
    let c = a.1.compare(b.1)
    if c != 0 {
      c
    } else {
      a.0.compare(b.0)
    }
  })
  if all.length() > k {
    all.truncate(k)
  }
  all
}

///|
fn brute_periodic_radius(
  points : @kdtree.Points,
  q : FixedArray[Double],
  r : Double,
  lengths : FixedArray[Double],
  metric : @kdtree.Metric,
) -> Array[Int32] {
  let wq = brute_wrap(q, lengths)
  let out : Array[Int32] = []
  for i in 0..<points.n {
    if brute_periodic_distance(points.point(i), wq, lengths, metric) <= r {
      out.push(i)
    }
  }
  out
}

///|
fn brute_periodic_box(
  points : @kdtree.Points,
  lo : FixedArray[Double],
  hi : FixedArray[Double],
) -> Array[Int32] {
  let out : Array[Int32] = []
  for i in 0..<points.n {
    let mut inside = true
    for j in 0..<points.dim {
      let x = points.at(i, j)
      let ok = if lo[j] <= hi[j] {
        x >= lo[j] && x <= hi[j]
      } else {
        x >= lo[j] || x <= hi[j]
      }
      if !ok {
        inside = false
        break
      }
    }
    if inside {
      out.push(i)
    }
  }
  out
}

///|
fn random_periodic_points(
  rng : Rng,
  n : Int32,
  lengths : FixedArray[Double],
  grid : Bool,
) -> @kdtree.Points raise {
  @kdtree.Points::from_rows(
    Array::makei(n, _ => {
      Array::makei(lengths.length(), j => {
        let length = lengths[j]
        let sample = rng.next() * length
        let v = if grid { sample.floor() } else { sample }
        if v >= length {
          0.0
        } else {
          v
        }
      })
    }),
  )
}

///|
fn check_periodic_queries(
  tree : @kdtree.KdTree,
  points : @kdtree.Points,
  lengths : FixedArray[Double],
  queries : Array[FixedArray[Double]],
  metric : @kdtree.Metric,
  k : Int32,
  r : Double,
  upper_bound : Double,
  msg : String,
) -> Unit raise Error {
  let knn_batch = tree.knn_many(queries, k, metric~, upper_bound~)
  let rad_batch = tree.radius_many(queries, r, metric~)
  for qi, q in queries {
    let got_knn = tree.knn(q, k, metric~, upper_bound~)
    assert_eq(
      got_knn.map(nb => (nb.index, nb.distance)),
      brute_periodic_knn(points, q, k, lengths, metric, upper_bound),
      msg="\{msg} knn q=\{qi}",
    )
    assert_eq(knn_batch[qi], got_knn, msg~)
    let want_rad = brute_periodic_radius(points, q, r, lengths, metric)
    assert_eq(
      tree.within_radius(q, r, metric~),
      want_rad,
      msg="\{msg} rad q=\{qi}",
    )
    assert_eq(rad_batch[qi], want_rad, msg~)
    assert_eq(tree.count_within(q, r, metric~), want_rad.length(), msg~)
  }
  let want_pairs : Array[(Int32, Int32)] = []
  for i in 0..<points.n {
    for j in brute_periodic_radius(points, points.point(i), r, lengths, metric) {
      if j > i {
        want_pairs.push((i, j))
      }
    }
  }
  assert_eq(tree.pairs_within(r, metric~), want_pairs, msg="\{msg} pairs")
}

///|
test "periodic queries match brute force on random uniform and per-axis tori" {
  let rng = { s: 20261219UL, }
  let metrics : Array[@kdtree.Metric] = [Euclidean, Manhattan, Chebyshev]
  let leaf_sizes = [1, 4, 16]
  let mut checked = 0
  for trial in 0..<24 {
    let n = 2 + trial * 9 % 47
    let dim = 1 + trial % 4
    let grid = trial % 2 == 0
    let uniform = trial % 3 == 0
    let lengths = if uniform {
      FixedArray::make(dim, 8.0)
    } else {
      FixedArray::makei(dim, j => 6.0 + (j * 2).to_double())
    }
    let boxsize : @kdtree.BoxSize = if uniform {
      Uniform(8.0)
    } else {
      PerAxis(lengths)
    }
    let points = random_periodic_points(rng, n, lengths, grid)
    let other = random_periodic_points(rng, 1 + trial % 17, lengths, grid)
    let queries = Array::makei(4, qi => {
      FixedArray::makei(dim, j => {
        if qi == 0 {
          points.at(0, j)
        } else {
          let shift = (qi - 2).to_double() * lengths[j]
          let v = rng.next() * lengths[j] + shift
          if grid {
            v.floor()
          } else {
            v
          }
        }
      })
    })
    let lo = FixedArray::makei(dim, j => rng.next() * (lengths[j] * 0.99))
    let hi = FixedArray::makei(dim, j => rng.next() * lengths[j])
    let r = if grid { (rng.next() * 4.0).floor() } else { rng.next() * 3.5 }
    let upper_bound = if trial % 2 == 0 { @double.infinity } else { 2.5 }
    for leaf_size in leaf_sizes {
      let tree = @kdtree.KdTree::new(points, leaf_size~, boxsize~)
      let right = @kdtree.KdTree::new(other, leaf_size~, boxsize~)
      let msg = "trial=\{trial}, leaf_size=\{leaf_size}"
      assert_eq(
        tree.within_box(lo, hi),
        brute_periodic_box(points, lo, hi),
        msg~,
      )
      for metric in metrics {
        check_periodic_queries(
          tree, points, lengths, queries, metric, 5, r, upper_bound, msg,
        )
        assert_eq(
          tree.distance_to(0, queries[1], metric~),
          brute_periodic_distance(
            points.point(0),
            brute_wrap(queries[1], lengths),
            lengths,
            metric,
          ),
          msg~,
        )
        let radii = [0.0, r, 100.0]
        let want_counts = radii.map(rad => {
          let mut sum = 0L
          for i in 0..<points.n {
            sum += brute_periodic_radius(
                other,
                points.point(i),
                rad,
                lengths,
                metric,
              )
              .length()
              .to_int64()
          }
          sum
        })
        assert_eq(
          tree.count_neighbors_many(right, radii, metric~),
          want_counts,
          msg~,
        )
        checked += 1
      }
    }
  }
  assert_true(checked >= 200)
}

///|
test "periodic boxsize validation and error handling" {
  let pts = @kdtree.Points::from_rows([[0.0, 0.0], [7.75, 3.5]])
  for
    bad in [
      0.0, -0.0, -1.0, @double.not_a_number, @double.infinity, @double.neg_infinity,
    ] {
    assert_eq(
      batch_error(() => ignore(@kdtree.KdTree::new(pts, boxsize=Uniform(bad)))),
      BadArgument("boxsize must be positive and finite"),
    )
    assert_eq(
      batch_error(() => {
        ignore(@kdtree.KdTree::new(pts, boxsize=PerAxis([8.0, bad])))
      }),
      BadArgument("boxsize in dimension 1 must be positive and finite"),
    )
  }
  assert_eq(
    batch_error(() => ignore(@kdtree.KdTree::new(pts, boxsize=PerAxis([8.0])))),
    DimensionMismatch(expected=2, got=1),
  )
  for bad_pt in [[-0.001, 0.0], [8.0, 0.0], [0.0, 8.0], [9.0, 1.0]] {
    let p = @kdtree.Points::from_rows([bad_pt])
    assert_true(
      batch_error(() => ignore(@kdtree.KdTree::new(p, boxsize=Uniform(8.0))))
      is BadArgument(_),
    )
  }
  let valid_edge = @kdtree.Points::from_rows([[-0.0, 0.0], [7.999999, 3.999999]])
  let tree = @kdtree.KdTree::new(valid_edge, boxsize=PerAxis([8.0, 4.0]))
  assert_eq(tree.within_box([0.0, 0.0], [8.0, 4.0]), [0, 1])
  assert_eq(tree.within_box([7.0, 3.0], [0.0, 0.0]), [0, 1])
  assert_eq(tree.within_box([7.999999, 3.999999], [7.999999, 3.999999]), [1])

  for
    bad_box in [
      ([-0.1, 0.0], [1.0, 1.0]),
      ([8.0, 0.0], [1.0, 1.0]),
      ([0.0, 0.0], [-0.1, 1.0]),
      ([0.0, 0.0], [8.1, 1.0]),
      ([0.0, 0.0], [1.0, 4.1]),
    ] {
    let (lo, hi) = bad_box
    assert_true(
      batch_error(() => {
        ignore(
          tree.within_box(
            FixedArray::from_array(lo),
            FixedArray::from_array(hi),
          ),
        )
      })
      is BadArgument(_),
    )
  }
  assert_eq(
    batch_error(() => {
      ignore(tree.within_box([@double.not_a_number, 0.0], [1.0, 1.0]))
    }),
    NotFinite(point=-1, dim=0),
  )
  assert_eq(
    batch_error(() => ignore(tree.within_box([0.0], [1.0, 1.0]))),
    DimensionMismatch(expected=2, got=1),
  )

  assert_eq(
    batch_error(() => ignore(tree.distance_to(-1, [0.0, 0.0]))),
    BadArgument("point index -1 is out of range"),
  )
  assert_eq(
    batch_error(() => ignore(tree.distance_to(2, [0.0, 0.0]))),
    BadArgument("point index 2 is out of range"),
  )

  let cart = @kdtree.KdTree::new(valid_edge)
  let diff_box = @kdtree.KdTree::new(valid_edge, boxsize=PerAxis([8.0, 5.0]))
  assert_eq(
    batch_error(() => ignore(tree.count_neighbors(cart, 1.0))),
    BadArgument("trees must use matching boxsize for count_neighbors"),
  )
  assert_eq(
    batch_error(() => ignore(tree.count_neighbors(diff_box, 1.0))),
    BadArgument("trees must use matching boxsize for count_neighbors"),
  )
}

///|
test "periodic empty and zero-dimensional point sets" {
  let empty2d = @kdtree.Points::from_rows([], empty_dim=2)
  let tree = @kdtree.KdTree::new(empty2d, boxsize=PerAxis([8.0, 12.0]))
  let q : FixedArray[Double] = [-1.0, 15.0]
  assert_eq(tree.knn(q, 3), [])
  assert_eq(tree.knn_many([q], 3), [[]])
  assert_eq(tree.within_radius(q, 1.0), [])
  assert_eq(tree.radius_many([q], 1.0), [[]])
  assert_eq(tree.count_within(q, 1.0), 0)
  assert_eq(tree.within_box([7.0, 10.0], [1.0, 2.0]), [])
  assert_eq(tree.pairs_within(1.0), [])
  let non_empty = @kdtree.KdTree::new(
    @kdtree.Points::from_rows([[0.0, 0.0]]),
    boxsize=Uniform(8.0),
  )
  assert_eq(tree.count_neighbors(non_empty, 1.0), 0L)

  let zero_dim = @kdtree.KdTree::new(
    @kdtree.Points::from_rows([[], []]),
    boxsize=Uniform(8.0),
  )
  assert_eq(zero_dim.knn([], 2).map(nb => nb.index), [0, 1])
  assert_eq(zero_dim.within_box([], []), [0, 1])
  assert_eq(zero_dim.count_neighbors(zero_dim, 0.0), 4L)
}

///|
test "periodic wrapping, pruning and README example" {
  let tiny_neg = @kdtree.Points::from_rows([[0.0], [4.0]])
  let wrap_tree = @kdtree.KdTree::new(tiny_neg, boxsize=Uniform(8.0))
  // -1e-20 + 8.0 rounds to 8.0, so wrapping clamps it to 0.0 rather than 8.0.
  assert_eq(wrap_tree.knn([-1.0e-20], 1)[0].index, 0)
  assert_eq(wrap_tree.within_radius([-8.0], 0.0), [0])
  assert_eq(wrap_tree.within_radius([8.0], 0.0), [0])

  let ring = @kdtree.Points::from_rows(Array::makei(1000, i => [i.to_double()]))
  let ring_tree = @kdtree.KdTree::new(
    ring,
    leaf_size=16,
    boxsize=Uniform(1000.0),
  )
  let (nn, nn_stats) = ring_tree.knn_with_stats([-0.25], 2)
  assert_eq(nn.map(nb => (nb.index, nb.distance)), [(0, 0.25), (999, 0.75)])
  assert_true(nn_stats.distance_evals < 100)

  let (all_rad, all_stats) = ring_tree.within_radius_with_stats([0.0], 1000.0)
  assert_eq(all_rad.length(), 1000)
  assert_eq(all_stats.nodes_visited, 1)
  assert_eq(all_stats.distance_evals, 0)
  assert_eq(ring_tree.count_within([0.0], 1000.0), 1000)

  let (all_box, box_stats) = ring_tree.within_box_with_stats([0.0], [1000.0])
  assert_eq(all_box.length(), 1000)
  assert_eq(box_stats.nodes_visited, 1)

  // Exact verification of the README periodic API example.
  let pts = @kdtree.Points::from_rows([[0.25, 0.25], [7.75, 0.25], [4.0, 4.0]])
  let ex_tree = @kdtree.KdTree::new(pts, boxsize=Uniform(8.0))
  let lines = ex_tree
    .knn([7.875, 0.25], 2, metric=Manhattan)
    .map(nb => "index \{nb.index}  distance \{nb.distance}")
  assert_eq(lines, ["index 1  distance 0.125", "index 0  distance 0.375"])
  assert_eq(ex_tree.within_box([7.5, 0.0], [0.5, 1.0]), [0, 1])
}
