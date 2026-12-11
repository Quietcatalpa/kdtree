///|
// Original recursive builder, kept as a reference for exact node layout.
fn KdTree::build_recursive_reference(
  self : KdTree,
  start : Int32,
  end : Int32,
) -> Int32 {
  let (lo, hi) = self.bounds(start, end)
  let id = self.nodes.length()
  self.nodes.push({ start, end, split_dim: -1, left: -1, right: -1, lo, hi, })
  if end - start <= self.leaf_size {
    return id
  }
  // widest side of the box
  let mut dim = 0
  let mut width = -1.0
  for j in 0..<self.points.dim {
    if hi[j] - lo[j] > width {
      width = hi[j] - lo[j]
      dim = j
    }
  }
  if width <= 0.0 {
    // all points coincide: keep them in one leaf
    return id
  }
  let split = 0.5 * (lo[dim] + hi[dim])
  // partition: coordinate < split to the left
  let mut mid = start
  for p in start..<end {
    if self.points.at(self.index[p], dim) < split {
      let t = self.index[p]
      self.index[p] = self.index[mid]
      self.index[mid] = t
      mid = mid + 1
    }
  }
  if mid == start {
    // slide the cut down to the smallest point
    let mut best = start
    for p in start..<end {
      if self.points.at(self.index[p], dim) <
        self.points.at(self.index[best], dim) {
        best = p
      }
    }
    let t = self.index[start]
    self.index[start] = self.index[best]
    self.index[best] = t
    mid = start + 1
  } else if mid == end {
    // slide the cut up to the largest point
    let mut best = start
    for p in start..<end {
      if self.points.at(self.index[p], dim) >
        self.points.at(self.index[best], dim) {
        best = p
      }
    }
    let t = self.index[end - 1]
    self.index[end - 1] = self.index[best]
    self.index[best] = t
    mid = end - 1
  }
  let left = self.build_recursive_reference(start, mid)
  let right = self.build_recursive_reference(mid, end)
  self.nodes[id] = { start, end, split_dim: dim, left, right, lo, hi, }
  id
}

///|
fn assert_same_build(points : Points, leaf_size : Int32) -> Unit raise Error {
  let want : KdTree = {
    points,
    leaf_size,
    index: FixedArray::makei(points.n, i => i),
    nodes: [],
    periodic: None,
  }
  if points.n > 0 {
    ignore(want.build_recursive_reference(0, points.n))
  }
  let got = KdTree::new(points, leaf_size~)
  let case = "n=\{points.n}, dim=\{points.dim}, leaf_size=\{leaf_size}"
  // Matching the permutation and each node's slice also matches the
  // ordered contents of every leaf.
  assert_eq(got.index, want.index, msg=case)
  assert_eq(got.nodes.length(), want.nodes.length(), msg=case)
  for id, node in got.nodes {
    let expected = want.nodes[id]
    let msg = "\{case}, node \{id}"
    assert_eq((node.start, node.end), (expected.start, expected.end), msg~)
    assert_eq(
      (node.split_dim, node.left, node.right),
      (expected.split_dim, expected.left, expected.right),
      msg~,
    )
    assert_eq(node.lo, expected.lo, msg~)
    assert_eq(node.hi, expected.hi, msg~)
  }
}

///|
test "iterative build preserves recursive layout on seeded random data" {
  let mut state = 20261211UL
  for trial in 0..<60 {
    let n = if trial < 2 { trial } else { 2 + trial * 13 % 211 }
    let dim = trial % 5
    let points = Points::from_rows(
      Array::makei(n, _ => {
        Array::makei(dim, _ => {
          state = state * 6364136223846793005UL + 1442695040888963407UL
          let sample = (state >> 11).to_double() / 9007199254740992.0
          if trial % 2 == 0 {
            (sample * 5.0).floor()
          } else {
            sample * 10.0 - 5.0
          }
        })
      }),
    )
    for leaf_size in [1, 4, 16, 64] {
      assert_same_build(points, leaf_size)
    }
  }
}

///|
test "iterative build preserves recursive layout when the cut slides" {
  // The positive midpoint overflows to +infinity and the negative one
  // to -infinity, exercising both empty-partition fallbacks.
  assert_same_build(Points::from_rows([[1.4e308], [1.3e308], [1.2e308]]), 1)
  assert_same_build(Points::from_rows([[-1.4e308], [-1.3e308], [-1.2e308]]), 1)
}
