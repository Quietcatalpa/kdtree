///|
fn run_json(
  points : String,
  args : Array[String],
  queries~ : String = "",
) -> Json raise Error {
  let text = @cli.run(["--json", "--points", "points.csv"] + args, path => {
    match path {
      "points.csv" => points
      "queries.csv" => queries
      _ => fail("no such file")
    }
  })
  @json.parse(text, reject_duplicate_keys=true)
}

///|
fn check_cli_golden(
  points : String,
  queries : String,
  args : Array[String],
  expected : String,
) -> Unit raise Error {
  let want = @json.parse(expected)
  let without_stats = @json.Replacer::exclude(["stats"])
  for leaf_size in ["1", "4", "32"] {
    let got = run_json(
      points,
      ["--label", "label", "--leaf-size", leaf_size] + args,
      queries~,
    )
    assert_eq(got.transform(without_stats), want, msg="leaf size \{leaf_size}")
  }
}

///|
test "JSON nearest preserves labels, column order, distances and statistics" {
  let got = run_json("label,x,y\n\"北, \"\"湾\"\"\\港\tA\",1,2\nother,4,6", [
    "--label", "label", "--cols", "y,x", "--query", "2,1", "--k", "2",
  ])
  let want : Json = {
    "mode": "nearest",
    "columns": ["y", "x"],
    "point_count": 2,
    "metric": "l2",
    "k": 2,
    "queries": [
      {
        "query": [2, 1],
        "neighbors": [
          { "index": 0, "label": "北, \"湾\"\\港\tA", "distance": 0 },
          { "index": 1, "label": "other", "distance": 5 },
        ],
        "stats": { "nodes_visited": 1, "distance_evals": 2 },
      },
    ],
  }
  assert_eq(got, want)
}

///|
test "JSON radius batch reports per-query statistics including zero work" {
  let got = run_json(
    "x\n-1\n0\n2",
    ["--queries", "queries.csv", "--radius", "1", "--metric", "manhattan"],
    queries="0\r\n\r\n9\r\n1",
  )
  let want : Json = {
    "mode": "radius",
    "columns": ["x"],
    "point_count": 3,
    "metric": "l1",
    "radius": 1,
    "queries": [
      {
        "query": [0],
        "neighbors": [
          { "index": 0, "label": "0", "distance": 1 },
          { "index": 1, "label": "1", "distance": 0 },
        ],
        "stats": { "nodes_visited": 1, "distance_evals": 3 },
      },
      {
        "query": [9],
        "neighbors": [],
        "stats": { "nodes_visited": 0, "distance_evals": 0 },
      },
      {
        "query": [1],
        "neighbors": [
          { "index": 1, "label": "1", "distance": 1 },
          { "index": 2, "label": "2", "distance": 1 },
        ],
        "stats": { "nodes_visited": 1, "distance_evals": 3 },
      },
    ],
  }
  assert_eq(got, want)
  let whole = run_json("x\n-1\n0\n2", ["--query", "0", "--radius", "2"])
  guard json_field(whole, "queries") is Some(Array([row])) else {
    fail("expected one query result")
  }
  assert_eq(
    json_field(row, "stats"),
    Some({ "nodes_visited": 1, "distance_evals": 0 }),
  )
}

///|
test "JSON boxes and pairs report their bounds, matches and total search work" {
  let points = "label,x\na,-1\nb,0\nc,2"
  let box = run_json(points, ["--label", "label", "--box", "0:2"])
  let want_box : Json = {
    "mode": "box",
    "columns": ["x"],
    "point_count": 3,
    "lo": [0],
    "hi": [2],
    "neighbors": [{ "index": 1, "label": "b" }, { "index": 2, "label": "c" }],
    "stats": { "nodes_visited": 1, "distance_evals": 0 },
  }
  assert_eq(box, want_box)
  let pairs = run_json(points, ["--label", "label", "--pairs", "1"])
  let want_pairs : Json = {
    "mode": "pairs",
    "columns": ["x"],
    "point_count": 3,
    "metric": "l2",
    "radius": 1,
    "pairs": [{ "indices": [0, 1], "labels": ["a", "b"], "distance": 1 }],
    "stats": { "nodes_visited": 3, "distance_evals": 9 },
  }
  assert_eq(pairs, want_pairs)
}

///|
test "JSON supports infinite radius and empty pair results" {
  let radius = run_json("x,y\n0,0\n1e200,0\n1.5e308,1.5e308", [
    "--query", "0,0", "--radius", "inf",
  ])
  let want : Json = {
    "mode": "radius",
    "columns": ["x", "y"],
    "point_count": 3,
    "metric": "l2",
    "radius": "Infinity",
    "queries": [
      {
        "query": [0, 0],
        "neighbors": [
          { "index": 0, "label": "0", "distance": 0 },
          { "index": 1, "label": "1", "distance": 1.0e200 },
          { "index": 2, "label": "2", "distance": "Infinity" },
        ],
        "stats": { "nodes_visited": 1, "distance_evals": 0 },
      },
    ],
  }
  assert_eq(radius, want)
  let pairs = run_json("x\n", ["--pairs", "0"])
  let want_pairs : Json = {
    "mode": "pairs",
    "columns": ["x"],
    "point_count": 0,
    "metric": "l2",
    "radius": 0,
    "pairs": [],
    "stats": { "nodes_visited": 0, "distance_evals": 0 },
  }
  assert_eq(pairs, want_pairs)
}

///|
test "JSON nearest includes a point whose distance overflows Double" {
  let got = run_json("x,y\n1.5e308,1.5e308\n3,4", [
    "--query", "0,0", "--k", "3", "--leaf-size", "1",
  ])
  let want : Json = {
    "mode": "nearest",
    "columns": ["x", "y"],
    "point_count": 2,
    "metric": "l2",
    "k": 3,
    "queries": [
      {
        "query": [0, 0],
        "neighbors": [
          { "index": 1, "label": "1", "distance": 5 },
          { "index": 0, "label": "0", "distance": "Infinity" },
        ],
        "stats": { "nodes_visited": 3, "distance_evals": 2 },
      },
    ],
  }
  assert_eq(got, want)
}

///|
test "JSON preserves the columns and query rows of a header-only points CSV" {
  let got = run_json(
    "label,x,y\n",
    [
      "--label", "label", "--cols", "y,x", "--queries", "queries.csv", "--radius",
      "1",
    ],
    queries="1,2\n3,4",
  )
  let want : Json = {
    "mode": "radius",
    "columns": ["y", "x"],
    "point_count": 0,
    "metric": "l2",
    "radius": 1,
    "queries": [
      {
        "query": [1, 2],
        "neighbors": [],
        "stats": { "nodes_visited": 0, "distance_evals": 0 },
      },
      {
        "query": [3, 4],
        "neighbors": [],
        "stats": { "nodes_visited": 0, "distance_evals": 0 },
      },
    ],
  }
  assert_eq(got, want)
}

///|
test "JSON flag does not consume a value and preserves usage errors" {
  assert_eq(run(["--json", "--help"]), @cli.usage)
  assert_eq(
    run([
      "--points", "cities.csv", "--json", "--label", "city", "--query", "1,2", "--k",
      "0",
    ]),
    "error: --k must be at least 1",
  )
  assert_eq(
    run([
      "--points", "cities.csv", "--label", "city", "--queries", "empty.csv", "--json",
    ]),
    "error: the queries file is empty",
  )
}

///|
fn coords_csv(q : FixedArray[Double]) -> String {
  q.iter().map(x => x.to_string()).collect().join(",")
}

///|
fn reference_neighbor(i : Int32, distance : Double) -> Json {
  { "index": i, "label": i.to_string(), "distance": distance }
}

///|
fn json_field(value : Json, key : String) -> Json? {
  if value is Object(fields) {
    fields.get(key)
  } else {
    None
  }
}

///|
test "JSON results equal exhaustive search across metrics and leaf sizes" {
  let rng = @random.Rand::chacha8(seed=b"kdtree-cli-json-seed-20261211-01")
  let metrics = [
    ("l1", @kdtree.Metric::Manhattan),
    ("l2", @kdtree.Metric::Euclidean),
    ("linf", @kdtree.Metric::Chebyshev),
  ]
  let without_stats = @json.Replacer::exclude(["stats"])
  for trial in 0..<12 {
    let n = 9 + trial
    let scale = if trial % 2 == 0 { 1.0 } else { 0.125 }
    let coord = () => (rng.int(limit=11) - 5).to_double() * scale
    let rows = Array::makei(n, _ => [coord(), coord()])
    rows[n - 1] = rows[0].copy()
    let pts = @kdtree.Points::from_rows(rows)
    let csv = "x,y\n" +
      Array::makei(n, i => coords_csv(pts.point(i))).join("\n")
    let queries : Array[FixedArray[Double]] = [
      pts.point(0),
      [0.0, 0.0],
      [coord(), coord()],
      [coord(), coord()],
    ]
    let queries_csv = queries.map(coords_csv).join("\n")
    let k = 1 + trial % 7
    let r = (trial % 4).to_double() * scale
    for leaf_size in ["1", "4", "32"] {
      let options = ["--leaf-size", leaf_size]
      for q in queries {
        let lo : FixedArray[Double] = [q[0] - scale, q[1] - 2.0 * scale]
        let hi : FixedArray[Double] = [q[0] + scale, q[1] + 2.0 * scale]
        let bounds = coords_csv(lo) + ":" + coords_csv(hi)
        let got = run_json(csv, options + ["--box", bounds])
        let want = @kdtree.brute_box(pts, lo, hi).map(i => {
          ({ "index": i, "label": i.to_string() } : Json)
        })
        assert_eq(
          json_field(got, "neighbors"),
          Some(Json::array(want)),
          msg="box trial \{trial}, leaf size \{leaf_size}, query \{coords_csv(q)}",
        )
      }
      for entry in metrics {
        let (name, metric) = entry
        let args = options + ["--metric", name]
        let batch = args + ["--queries", "queries.csv"]
        let nearest = run_json(
          csv,
          batch + ["--k", k.to_string()],
          queries=queries_csv,
        )
        let radius = run_json(
          csv,
          batch + ["--radius", r.to_string()],
          queries=queries_csv,
        )
        let want_nearest = queries.map(q => {
          let ns = @kdtree.brute_knn(pts, q, k, metric~).map(nb => {
            reference_neighbor(nb.index, nb.distance)
          })
          ({ "query": q, "neighbors": ns } : Json)
        })
        let want_radius = queries.map(q => {
          let ns = @kdtree.brute_radius(pts, q, r, metric~).map(i => {
            reference_neighbor(i, metric.distance(pts.point(i), q))
          })
          ({ "query": q, "neighbors": ns } : Json)
        })
        let context = "trial \{trial}, leaf size \{leaf_size}, metric \{name}"
        assert_eq(
          json_field(nearest.transform(without_stats), "queries"),
          Some(Json::array(want_nearest)),
          msg="nearest \{context}",
        )
        assert_eq(
          json_field(radius.transform(without_stats), "queries"),
          Some(Json::array(want_radius)),
          msg="radius \{context}",
        )

        let pairs = run_json(csv, args + ["--pairs", r.to_string()])
        let want_pairs : Array[Json] = []
        for i in 0..<n {
          let a = pts.point(i)
          for j in @kdtree.brute_radius(pts, a, r, metric~) {
            if j > i {
              want_pairs.push({
                "indices": [i, j],
                "labels": [i.to_string(), j.to_string()],
                "distance": metric.distance(a, pts.point(j)),
              })
            }
          }
        }
        assert_eq(
          json_field(pairs, "pairs"),
          Some(Json::array(want_pairs)),
          msg="pairs \{context}",
        )
      }
    }
  }
}

///|
test "JSON boxsize supports periodic nearest, radius, box and pairs" {
  let points = "label,x,y\na,0.25,0.25\nb,7.75,0.25\nc,4,4"
  let nearest = run_json(points, [
    "--label", "label", "--boxsize", "8", "--query", "7.875,0.25", "--k", "2", "--metric",
    "l1",
  ])
  let want_nearest : Json = {
    "mode": "nearest",
    "columns": ["x", "y"],
    "point_count": 3,
    "metric": "l1",
    "k": 2,
    "queries": [
      {
        "query": [7.875, 0.25],
        "neighbors": [
          { "index": 1, "label": "b", "distance": 0.125 },
          { "index": 0, "label": "a", "distance": 0.375 },
        ],
        "stats": { "nodes_visited": 1, "distance_evals": 3 },
      },
    ],
  }
  assert_eq(nearest, want_nearest)

  let radius = run_json(points, [
    "--label", "label", "--boxsize", "8", "--query", "-0.25,0.25", "--radius", "0.5",
  ])
  let want_radius : Json = {
    "mode": "radius",
    "columns": ["x", "y"],
    "point_count": 3,
    "metric": "l2",
    "radius": 0.5,
    "queries": [
      {
        "query": [-0.25, 0.25],
        "neighbors": [
          { "index": 0, "label": "a", "distance": 0.5 },
          { "index": 1, "label": "b", "distance": 0 },
        ],
        "stats": { "nodes_visited": 1, "distance_evals": 3 },
      },
    ],
  }
  assert_eq(radius, want_radius)

  let box = run_json(points, [
    "--label", "label", "--boxsize", "8", "--box", "7.5,0:0.5,1",
  ])
  let want_box : Json = {
    "mode": "box",
    "columns": ["x", "y"],
    "point_count": 3,
    "lo": [7.5, 0],
    "hi": [0.5, 1],
    "neighbors": [{ "index": 0, "label": "a" }, { "index": 1, "label": "b" }],
    "stats": { "nodes_visited": 1, "distance_evals": 0 },
  }
  assert_eq(box, want_box)

  let pairs = run_json(points, [
    "--label", "label", "--boxsize", "8", "--pairs", "0.5", "--metric", "linf",
  ])
  let want_pairs : Json = {
    "mode": "pairs",
    "columns": ["x", "y"],
    "point_count": 3,
    "metric": "linf",
    "radius": 0.5,
    "pairs": [{ "indices": [0, 1], "labels": ["a", "b"], "distance": 0.5 }],
    "stats": { "nodes_visited": 3, "distance_evals": 9 },
  }
  assert_eq(pairs, want_pairs)

  let empty_box = run_json("label,x,y\n", [
    "--label", "label", "--boxsize", "8", "--box", "7.5,0:0.5,1",
  ])
  let want_empty : Json = {
    "mode": "box",
    "columns": ["x", "y"],
    "point_count": 0,
    "lo": [7.5, 0],
    "hi": [0.5, 1],
    "neighbors": [],
    "stats": { "nodes_visited": 0, "distance_evals": 0 },
  }
  assert_eq(empty_box, want_empty)
}

///|
test "JSON header-only CSV without boxsize supports nearest and box" {
  let nearest = run_json("label,x,y\n", [
    "--label", "label", "--cols", "y,x", "--query", "1,2", "--k", "2",
  ])
  let want_nearest : Json = {
    "mode": "nearest",
    "columns": ["y", "x"],
    "point_count": 0,
    "metric": "l2",
    "k": 2,
    "queries": [
      {
        "query": [1, 2],
        "neighbors": [],
        "stats": { "nodes_visited": 0, "distance_evals": 0 },
      },
    ],
  }
  assert_eq(nearest, want_nearest)

  let box = run_json("label,x,y\n", [
    "--label", "label", "--cols", "y,x", "--box", "1,2:3,4",
  ])
  let want_box : Json = {
    "mode": "box",
    "columns": ["y", "x"],
    "point_count": 0,
    "lo": [1, 2],
    "hi": [3, 4],
    "neighbors": [],
    "stats": { "nodes_visited": 0, "distance_evals": 0 },
  }
  assert_eq(box, want_box)
}
