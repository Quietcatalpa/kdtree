///|
fn[T] measure_median_us(
  queries : Array[FixedArray[Double]],
  warmup_batches : Int32,
  batches : Int32,
  query : (FixedArray[Double]) -> T raise @kdtree.KdError,
) -> (Double, Array[Double]) raise @kdtree.KdError {
  ignore(mean_query_us(queries, warmup_batches, query))
  let samples = []
  for _ in 0..<batches {
    samples.push(mean_query_us(queries, 1, query))
  }
  let ordered = samples.copy()
  ordered.sort()
  (ordered[batches / 2], samples)
}

///|
fn run_radius_count() -> Unit raise @kdtree.KdError {
  let width = 1000
  let height = 100
  let n = width * height
  let dim = 2
  let leaf_size = 16
  let queries : Array[FixedArray[Double]] = Array::makei(64, i => {
    [(i * 37 % width).to_double(), (i * 19 % height).to_double()]
  })
  let points = @kdtree.Points::from_rows(
    Array::makei(n, i => [(i % width).to_double(), (i / width).to_double()]),
  )
  let tree = @kdtree.KdTree::new(points, leaf_size~)
  let build_ms = mean_build_ms(points, leaf_size)
  println("radius count (L2)")
  println("points,dimensions,scenario,build_ms,kdtree_us,collect_us,speedup")
  // Run sparse first. Warm the short queries for longer to let the JS JIT settle.
  for
    (scenario, r, expected, warmup_batches) in [
      ("sparse", 0.0, 1, 256),
      ("dense", @double.infinity, n, 5),
    ] {
    let count = (q : FixedArray[Double]) => tree.count_within(q, r)
    let collect = (q : FixedArray[Double]) => tree.within_radius(q, r).length()
    for i, q in queries {
      let (indices, stats) = tree.within_radius_with_stats(q, r)
      guard count(q) == indices.length() && indices.length() == expected else {
        abort("Radius count mismatch for \{scenario}, query=\{i}")
      }
      if expected == n {
        guard stats.nodes_visited == 1 && stats.distance_evals == 0 else {
          abort("Dense radius query did not accept the root for query=\{i}")
        }
      }
    }
    let batches = 9
    let (count_us, samples) = measure_median_us(
      queries, warmup_batches, batches, count,
    )
    let (collect_us, collect_samples) = measure_median_us(
      queries, warmup_batches, batches, collect,
    )
    println(
      "\{n},\{dim},\{scenario},\{build_ms},\{count_us},\{collect_us},\{collect_us / count_us}",
    )
    let raw_us = samples.map(us => us.to_string()).join(",")
    println("radius_count_samples_us,\{scenario},\{raw_us}")
    let raw_collect_us = collect_samples.map(us => us.to_string()).join(",")
    println("radius_collect_samples_us,\{scenario},\{raw_collect_us}")
  }
}
