///|
fn[T] time_ms(
  reps : Int32,
  action : () -> T raise @kdtree.KdError,
) -> Double raise @kdtree.KdError {
  let sink = @timing.Bench()
  let start = @timing.monotonic_clock_start()
  for _ in 0..<reps {
    sink.keep(action())
  }
  @timing.monotonic_clock_end(start) / (1000.0 * reps.to_double())
}

///|
fn measure(n : Int32, d : Int32) -> Unit raise @kdtree.KdError {
  let mut state : Int64 = 20261212
  let rows = Array::makei(n + 64, _ => {
    Array::makei(d, _ => {
      state = state * 48271 % 2147483647
      state.to_double() / 2147483647.0
    })
  })
  let queries = Array::makei(64, i => FixedArray::makei(d, j => rows[n + i][j]))
  let points = @kdtree.Points::from_rows(rows[0:n].to_owned())
  let other = @kdtree.KdTree::new(
    @kdtree.Points::from_rows(rows[n:].to_owned()),
    leaf_size=16,
  )
  let tree = @kdtree.KdTree::new(points, leaf_size=16)
  let radius = 0.05
  let nearest = tree.knn_many(queries, 5)
  let mut checksum = 0
  for results in nearest {
    for nb in results {
      checksum += nb.index
    }
  }
  let count = tree.count_neighbors(other, radius)
  let mut hits = 0
  for indices in tree.radius_many(queries, radius) {
    hits += indices.length()
  }
  guard hits.to_int64() == count else { abort("pair count mismatch") }
  for i in 0..<4 {
    let build = time_ms(1, () => @kdtree.KdTree::new(points, leaf_size=16))
    let one = time_ms(10, () => tree.knn_many(queries, 1))
    let five = time_ms(10, () => tree.knn_many(queries, 5))
    let ball = time_ms(10, () => tree.radius_many(queries, radius))
    let pairs = time_ms(1, () => tree.count_neighbors(other, radius))
    if i > 0 {
      println(
        "\{n},\{d},\{build},\{one},\{five},\{ball},\{pairs},\{checksum},\{count}",
      )
    }
  }
}

///|
fn main {
  try {
    for n in [10000, 100000] {
      for d in [2, 3, 5, 8] {
        measure(n, d)
      }
    }
  } catch {
    e => abort((e : Error).to_string())
  }
}
