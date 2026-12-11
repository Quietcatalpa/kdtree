// Example: k-nearest-neighbour classification with a KdTree.
//
// Two interleaved half-moons (a classic non-linear problem) are generated
// deterministically; the first 600 points train, the last 200 test. Each
// test point gets the majority label of its k nearest training points.
//
//   moon run examples/knn_classify   (entry point)

///|
priv struct Lcg {
  mut s : UInt64
}

///|
fn Lcg::next(self : Lcg) -> Double {
  self.s = self.s * 6364136223846793005UL + 1442695040888963407UL
  (self.s >> 11).to_double() / 9007199254740992.0
}

///|
/// Generates `n` synthetic points on two interleaved noisy half-moons.
///
/// Even indices get label `0` (upper moon); odd indices get label `1` (lower moon).
///
/// Parameters:
/// - `n`: Total number of points to generate.
/// - `noise`: Uniform jitter amplitude added to both `x` and `y`.
/// - `seed`: 64-bit seed for the deterministic linear congruential generator.
///
/// ```mbt check
/// test {
///   let (pts, labels) = @moons.moons(6, 0.1, 2026UL)
///   assert_eq(pts.length(), 6)
///   assert_eq(labels, [0, 1, 0, 1, 0, 1])
/// }
/// ```
pub fn moons(
  n : Int32,
  noise : Double,
  seed : UInt64,
) -> (Array[Array[Double]], Array[Int32]) {
  let rng = { s: seed, }
  let pts : Array[Array[Double]] = []
  let labels : Array[Int32] = []
  let pi = 3.141592653589793
  for i in 0..<n {
    let t = rng.next() * pi
    let label = i % 2
    // cos/sin by series would be overkill: use the core math package
    let (x, y) = if label == 0 {
      (@math.cos(t), @math.sin(t))
    } else {
      (1.0 - @math.cos(t), 0.5 - @math.sin(t))
    }
    pts.push([x + noise * (rng.next() - 0.5), y + noise * (rng.next() - 0.5)])
    labels.push(label)
  }
  (pts, labels)
}

///|
/// Predicts the binary label (`0` or `1`) for query `q` by majority vote among
/// its `k` nearest neighbors in `tree`. Ties go to the nearest neighbor's label.
///
/// Parameters:
/// - `tree`: `KdTree` built over the training points.
/// - `labels`: Training labels indexed by point index (`0` or `1`).
/// - `q`: Query coordinates matching `tree.points.dim`.
/// - `k`: Number of nearest neighbors to vote; must be at least `1`.
///
/// Errors:
/// - Raises `@kdtree.KdError` if `tree.knn` rejects `q` or `k`.
///
/// ```mbt check
/// test {
///   let pts = @kdtree.Points::from_rows([[0.0, 0.0], [10.0, 10.0]])
///   let tree = @kdtree.KdTree::new(pts)
///   assert_eq(@moons.classify(tree, [0, 1], [0.1, 0.1], 1), 0)
/// }
/// ```
pub fn classify(
  tree : @kdtree.KdTree,
  labels : Array[Int32],
  q : FixedArray[Double],
  k : Int32,
) -> Int32 raise {
  let nn = tree.knn(q, k)
  let mut votes1 = 0
  for nb in nn {
    votes1 = votes1 + labels[nb.index]
  }
  let votes0 = nn.length() - votes1
  if votes1 > votes0 {
    1
  } else if votes0 > votes1 {
    0
  } else {
    labels[nn[0].index]
  }
}

///|
/// Trains on the first 600 seeded half-moon points and evaluates `classify` on
/// the remaining 200 held-out points for `k` neighbors.
///
/// Parameters:
/// - `k`: Number of nearest neighbors used in each vote; must be at least `1`.
///
/// Errors:
/// - Raises `@kdtree.KdError` if `k < 1` or tree operations fail.
///
/// ```mbt check
/// test {
///   let (accuracy, cm) = @moons.evaluate(5)
///   assert_true(accuracy > 0.9)
///   assert_eq(cm[0][0] + cm[0][1] + cm[1][0] + cm[1][1], 200)
/// }
/// ```
pub fn evaluate(k : Int32) -> (Double, Array[Array[Int32]]) raise {
  let (pts, labels) = moons(800, 0.6, 2026UL)
  let train = @kdtree.Points::from_rows(pts[0:600].to_owned())
  let train_labels = labels[0:600].to_owned()
  let tree = @kdtree.KdTree::new(train)
  let confusion = [[0, 0], [0, 0]]
  let mut correct = 0
  for i in 600..<800 {
    let guess = classify(tree, train_labels, FixedArray::from_array(pts[i]), k)
    confusion[labels[i]][guess] = confusion[labels[i]][guess] + 1
    if guess == labels[i] {
      correct = correct + 1
    }
  }
  (correct.to_double() / 200.0, confusion)
}
