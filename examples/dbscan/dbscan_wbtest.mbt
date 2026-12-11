///|
fn check_dbscan_golden(
  points : @kdtree.Points,
  eps : Double,
  min_samples : Int32,
  metric : @kdtree.Metric,
  expected : Array[Int32],
) -> Unit raise {
  assert_eq(points.n, expected.length())
  for leaf_size in [1, 4, 32] {
    let got = dbscan(points, eps, min_samples, metric~, leaf_size~)
    assert_eq(
      got.labels.length(),
      expected.length(),
      msg="leaf_size \{leaf_size}",
    )
    for i in 0..<expected.length() {
      assert_eq(
        got.labels[i],
        expected[i],
        msg="leaf_size \{leaf_size}, point \{i}",
      )
    }
  }
}

///|
fn check_dbscan_invariants(
  points : @kdtree.Points,
  eps : Double,
  min_samples : Int32,
  result : DbscanResult,
  metric~ : @kdtree.Metric = Euclidean,
) -> Unit raise {
  let n = points.n
  assert_eq(result.labels.length(), n)
  let neighborhoods : Array[Array[Int32]] = []
  let is_core = Array::make(n, false)
  let mut core_count = 0
  for i in 0..<n {
    let nb = @kdtree.brute_radius(points, points.point(i), eps, metric~)
    neighborhoods.push(nb)
    if nb.length() >= min_samples {
      is_core[i] = true
      core_count += 1
    }
  }
  assert_eq(result.core_count, core_count)
  let mut next_cluster = 0
  let mut total_clustered = 0
  let mut noise = 0
  for i in 0..<n {
    let label = result.labels[i]
    if is_core[i] {
      assert_true(label >= 0 && label <= next_cluster, msg="core \{i}")
      if label == next_cluster {
        next_cluster += 1
      }
      for j in neighborhoods[i] {
        if is_core[j] {
          assert_eq(result.labels[j], label, msg="core edge \{i}-\{j}")
        }
      }
      total_clustered += 1
    } else {
      let mut first_core_cluster = NOISE_LABEL
      for j in neighborhoods[i] {
        if is_core[j] {
          first_core_cluster = result.labels[j]
          break
        }
      }
      assert_eq(label, first_core_cluster, msg="non-core \{i}")
      if label == NOISE_LABEL {
        noise += 1
      } else {
        total_clustered += 1
      }
    }
  }
  assert_eq(result.noise_count, noise)
  assert_eq(result.cluster_sizes.length(), next_cluster)
  let mut size_sum = 0
  for size in result.cluster_sizes {
    assert_true(size >= 1)
    size_sum += size
  }
  assert_eq(size_sum, total_clustered)
}

///|
test "dbscan default moons dataset satisfies brute-force invariants" {
  let points = default_dataset()
  assert_eq(points.n, 320)
  let result = dbscan(points, DEFAULT_EPS, DEFAULT_MIN_SAMPLES)
  check_dbscan_invariants(points, DEFAULT_EPS, DEFAULT_MIN_SAMPLES, result)
  assert_true(result.cluster_sizes.length() >= 2)
  assert_true(result.noise_count > 0)
}

///|
test "dbscan deterministic cluster ordering and smallest-core border tie-break" {
  // Cluster 0 core chain starts at 0 and reaches 12; Cluster 1 is at 5..8.
  // Border point 15 touches both core 5 (cluster 1) and core 12 (cluster 0),
  // so it must join cluster 1 (the smaller core neighbor index).
  let points = @kdtree.Points::from_rows([
    [0.0, 0.0],
    [0.0, 0.4],
    [0.0, -0.4],
    [0.5, 0.0],
    [1.3, 0.0],
    [4.8, 0.5],
    [5.4, 0.5],
    [5.4, 0.9],
    [5.4, 0.1],
    [2.1, 0.0],
    [2.1, 0.4],
    [2.9, 0.5],
    [3.4, 0.5],
    [2.9, 0.9],
    [2.9, 0.1],
    [4.1, 0.5],
    [10.0, 10.0],
  ])
  let result = dbscan(points, 1.0, 4)
  check_dbscan_invariants(points, 1.0, 4, result)
  check_dbscan_golden(points, 1.0, 4, Euclidean, [
    0, 0, 0, 0, 0, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 1, -1,
  ])
  assert_eq(result.labels[0], 0)
  assert_eq(result.labels[12], 0)
  assert_eq(result.labels[5], 1)
  assert_eq(result.labels[15], 1)
  assert_eq(result.labels[16], -1)
}

///|
test "dbscan validates parameters cleanly" {
  let points = @kdtree.Points::from_rows([[0.0, 0.0], [1.0, 1.0]])
  let nan = @string.parse_double("nan")
  let inf = @string.parse_double("inf")
  let cases : Array[(Double, Int32, Int32, String)] = [
    (-0.1, 2, 16, "eps"),
    (nan, 2, 16, "eps"),
    (inf, 2, 16, "eps"),
    (0.5, 0, 16, "min_samples"),
    (0.5, 2, 0, "leaf_size"),
  ]
  for item in cases {
    let (eps, min_samples, leaf_size, expected_part) = item
    let msg = try {
      ignore(dbscan(points, eps, min_samples, leaf_size~))
      "ok"
    } catch {
      e => format_error(e)
    }
    assert_true(msg.contains(expected_part), msg="got \{msg}")
  }
}

///|
test "dbscan CLI parses options, formats output, and reports bad flags" {
  let help = run_cli(["--help"])
  assert_true(help.contains("usage: dbscan"))
  let summary = run_cli([
    "--eps", "0.25", "--min-samples", "5", "--metric", "l2",
  ])
  assert_true(
    summary.contains("DBSCAN(eps=0.25, min_samples=5, metric=L2): 320 points"),
  )
  assert_true(summary.contains("noise:"))
  let csv = run_cli(["--csv"])
  let lines = csv.trim_end(chars="\n").split("\n").collect()
  assert_eq(lines[0], "index,x,y,cluster")
  assert_eq(lines.length(), 321)
  for
    bad_argv in [
      ["--unknown"],
      ["--eps"],
      ["--eps", "abc"],
      ["--eps", "-1"],
      ["--min-samples", "0"],
      ["--min-samples", "abc"],
      ["--metric", "cosine"],
    ] {
    let err = try {
      ignore(run_cli(bad_argv))
      "ok"
    } catch {
      e => format_error(e)
    }
    let joined = bad_argv.join(" ")
    assert_true(err.has_prefix("error:"), msg="bad argv \{joined} -> \{err}")
  }
}
