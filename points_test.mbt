///|
fn square() -> @kdtree.Points raise {
  @kdtree.Points::from_rows([
    [0.0, 0.0],
    [1.0, 0.0],
    [0.0, 1.0],
    [1.0, 1.0],
    [3.0, 3.0],
  ])
}

///|
test "metrics" {
  let a : FixedArray[Double] = [0.0, 0.0]
  let b : FixedArray[Double] = [3.0, -4.0]
  inspect(@kdtree.Metric::Euclidean.distance(a, b), content="5")
  inspect(@kdtree.Metric::Manhattan.distance(a, b), content="7")
  inspect(@kdtree.Metric::Chebyshev.distance(a, b), content="4")
}

///|
test "brute-force k nearest, ties by index" {
  let p = square()
  let nn = @kdtree.brute_knn(p, [0.0, 0.0], 3)
  debug_inspect(
    nn.map(x => x.index),
    content=(
      #|[0, 1, 2]
    ),
  )
  debug_inspect(
    nn.map(x => x.distance),
    content=(
      #|[0, 1, 1]
    ),
  )
  // asking for more neighbours than points returns all of them
  inspect(@kdtree.brute_knn(p, [0.0, 0.0], 9).length(), content="5")
  let l1 = @kdtree.brute_knn(p, [0.5, 0.5], 4, metric=Manhattan)
  debug_inspect(
    l1.map(x => x.index),
    content=(
      #|[0, 1, 2, 3]
    ),
  )
}

///|
test "brute-force radius and box are inclusive" {
  let p = square()
  debug_inspect(
    @kdtree.brute_radius(p, [0.0, 0.0], 1.0),
    content=(
      #|[0, 1, 2]
    ),
  )
  debug_inspect(
    @kdtree.brute_radius(p, [0.0, 0.0], 1.0, metric=Chebyshev),
    content=(
      #|[0, 1, 2, 3]
    ),
  )
  debug_inspect(
    @kdtree.brute_box(p, [0.0, 0.0], [1.0, 0.5]),
    content=(
      #|[0, 1]
    ),
  )
}

///|
test "input validation" {
  let r1 = try {
    ignore(@kdtree.Points::from_rows([[1.0, 2.0], [3.0]]))
    "ok"
  } catch {
    DimensionMismatch(expected~, got~) => "DimensionMismatch \{expected} \{got}"
    _ => "other"
  }
  inspect(r1, content="DimensionMismatch 2 1")
  let r2 = try {
    ignore(@kdtree.Points::from_rows([[1.0, @double.infinity]]))
    "ok"
  } catch {
    NotFinite(point~, dim~) => "NotFinite \{point} \{dim}"
    _ => "other"
  }
  inspect(r2, content="NotFinite 0 1")
  let p = square()
  let r3 = try {
    ignore(@kdtree.brute_knn(p, [0.0], 1))
    "ok"
  } catch {
    DimensionMismatch(..) => "DimensionMismatch"
    _ => "other"
  }
  inspect(r3, content="DimensionMismatch")
  let r4 = try {
    ignore(@kdtree.brute_knn(p, [0.0, 0.0], 0))
    "ok"
  } catch {
    BadArgument(_) => "BadArgument"
    _ => "other"
  }
  inspect(r4, content="BadArgument")
  let r5 = try {
    ignore(@kdtree.brute_box(p, [1.0, 1.0], [0.0, 2.0]))
    "ok"
  } catch {
    BadArgument(_) => "BadArgument"
    _ => "other"
  }
  inspect(r5, content="BadArgument")
}
