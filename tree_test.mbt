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
fn same(a : Array[@kdtree.Neighbor], b : Array[@kdtree.Neighbor]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i in 0..<a.length() {
    if a[i].index != b[i].index || a[i].distance != b[i].distance {
      return false
    }
  }
  true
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
          let want = @kdtree.brute_knn(pts, q, k, metric~)
          assert_true(
            same(tree.knn(q, k, metric~), want),
            msg="trial \{trial} k \{k}",
          )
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
}
