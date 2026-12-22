///|
let cities : String =
  #|city,lon,lat
  #|Beijing,116.40,39.90
  #|Tianjin,117.20,39.13
  #|Shijiazhuang,114.51,38.04
  #|Qingdao,120.38,36.07
  #|Weihai,122.12,37.51
  #|Yantai,121.45,37.46

///|
fn reader(path : String) -> String raise {
  match path {
    "cities.csv" => cities
    "queries.csv" => "121.5,37.5\r\n\r\n  \"116.4\", 39.9 \r\n"
    "latitudes.csv" => "37.5\n0\n39.9"
    "wrong_dim.csv" => "121.5,37.5\n\n116.4"
    "text.csv" => "121.5,37.5\n116.4,west"
    "nonfinite.csv" => "121.5,inf"
    "empty.csv" => "\r\n  \n"
    "header.csv" => "lon,lat\r\n \n"
    "quoted.csv" =>
      "\r\n name , x , y \r\n \"A, \"\"North\"\"\" , \"2\" , 8 \r\n  \r\n B , 6 , 3 \r\n"
    "torus.csv" =>
      "label,x,y\na,0.25,0.25\nb,7.75,0.25\nc,4.0,4.0\nd,0.25,7.5\n"
    "cities15.csv" =>
      (
        #|city,lon,lat
        #|Beijing,116.40,39.90
        #|Tianjin,117.20,39.13
        #|Shijiazhuang,114.51,38.04
        #|Jinan,117.00,36.65
        #|Qingdao,120.38,36.07
        #|Weihai,122.12,37.51
        #|Yantai,121.45,37.46
        #|Dalian,121.61,38.91
        #|Shenyang,123.43,41.80
        #|Taiyuan,112.55,37.87
        #|Zhengzhou,113.62,34.75
        #|Shanghai,121.47,31.23
        #|Nanjing,118.80,32.06
        #|Hangzhou,120.16,30.27
        #|Wuhan,114.31,30.59
      )
    "bad_points.csv" => "x,y\r\n1,2\r\n \r\n3,west\r\n"
    "bad_queries.csv" => "\r\n1,2\r\n \r\n3,west\r\n"
    "mixed_points.csv" => "x,y\r\n1,inf\r\n \r\n3,west\r\n"
    "mixed_queries.csv" => "\r\n1,inf\r\n \r\n3,west\r\n"
    "bad_query_width.csv" => "1,2\r\n \r\nwest\r\n"
    _ => fail("no such file")
  }
}

///|
fn run(args : Array[String]) -> String {
  @cli.run(args, reader) catch {
    @cli.Usage(msg) => "error: " + msg
  }
}

///|
test "k nearest with labels" {
  inspect(
    run([
      "--points", "cities.csv", "--label", "city", "--query", "116.4,39.9", "--k",
      "2",
    ]),
    content=(
      #|2 nearest of 6 points (L2)
      #|rank  label         distance
      #|1     Beijing       0
      #|2     Tianjin       1.11036
      #|
    ),
  )
}

///|
test "radius, box, pairs and metrics" {
  inspect(
    run([
      "--points", "cities.csv", "--label", "city", "--query", "121.5,37.5", "--radius",
      "1.0",
    ]),
    content=(
      #|2 of 6 points within 1.0 (L2)
      #|Weihai        0.620081
      #|Yantai        0.064031
      #|
    ),
  )
  inspect(
    run(["--points", "cities.csv", "--label", "city", "--box", "120,36:123,38"]),
    content=(
      #|3 of 6 points inside the box
      #|Qingdao
      #|Weihai
      #|Yantai
      #|
    ),
  )
  inspect(
    run([
      "--points", "cities.csv", "--label", "city", "--pairs", "1.0", "--metric",
      "linf",
    ]),
    content=(
      #|2 pairs within 1.0 (Linf) among 6 points
      #|Beijing	Tianjin	0.8
      #|Weihai	Yantai	0.67
      #|
    ),
  )
}

///|
test "errors are reported, not thrown" {
  inspect(
    run(["--points", "missing.csv", "--query", "1,2"]),
    content=(
      #|error: cannot read missing.csv
    ),
  )
  inspect(
    run(["--points", "cities.csv", "--query", "1,2"]),
    content=(
      #|error: line 2: "Beijing" in column city is not a number
    ),
  )
  inspect(
    run(["--points", "cities.csv", "--label", "city", "--query", "1,2,3"]),
    content=(
      #|error: --query needs 2 coordinates (lon,lat)
    ),
  )
  inspect(
    run([
      "--points", "cities.csv", "--label", "city", "--query", "1,2", "--metric",
      "l3",
    ]),
    content=(
      #|error: unknown metric l3; use l1, l2 or linf
    ),
  )
  inspect(
    run(["--query"]),
    content=(
      #|error: unexpected argument "--query"
      #|usage: kdtree --points FILE [--cols x,y] [--label NAME]
      #|              [--metric l1|l2|linf] [--leaf-size N] [--json]
      #|              [--boxsize L[,L...]]
      #|              ((--query X,Y | --queries FILE) [--k K | --radius R]
      #|               | --box LO,LO:HI,HI | --pairs R)
      #|
      #|--points reads a CSV with a header line. --cols selects numeric columns
      #|(default: every column except --label).
      #|--queries reads a CSV without a header, one query per row, in coordinate
      #|column order.
      #|--boxsize enables periodic distances with one length or one per column.
      #|It also applies to seam-crossing --box (lo > hi); points must lie in [0, L).
      #|--json prints one JSON object with results and search statistics.
    ),
  )
}

///|
test "batch k nearest groups follow CSV row order" {
  inspect(
    run([
      "--points", "cities.csv", "--label", "city", "--queries", "queries.csv", "--k",
      "2", "--metric", "l1",
    ]),
    content=(
      #|query 1
      #|2 nearest of 6 points (L1)
      #|rank  label         distance
      #|1     Yantai        0.09
      #|2     Weihai        0.63
      #|
      #|query 2
      #|2 nearest of 6 points (L1)
      #|rank  label         distance
      #|1     Beijing       0
      #|2     Tianjin       1.57
      #|
    ),
  )
}

///|
test "batch radius uses selected columns and reports empty groups" {
  inspect(
    run([
      "--points", "cities.csv", "--label", "city", "--cols", "lat", "--queries",
      "latitudes.csv", "--radius", "0.05",
    ]),
    content=(
      #|query 1
      #|2 of 6 points within 0.05 (L2)
      #|Weihai        0.01
      #|Yantai        0.04
      #|
      #|query 2
      #|0 of 6 points within 0.05 (L2)
      #|
      #|query 3
      #|1 of 6 points within 0.05 (L2)
      #|Beijing       0
      #|
    ),
  )
}

///|
test "invalid batch files and conflicting options report usage errors" {
  let args = ["--points", "cities.csv", "--label", "city", "--queries"]
  assert_eq(run(args + ["missing.csv"]), "error: cannot read missing.csv")
  assert_eq(
    run(args + ["wrong_dim.csv"]),
    "error: --queries line 3: expected 2 coordinates, got 1",
  )
  assert_eq(
    run(args + ["text.csv"]),
    "error: --queries line 2: \"west\" is not a number",
  )
  assert_eq(
    run(args + ["nonfinite.csv"]),
    "error: --queries line 1: coordinates must be finite",
  )
  assert_eq(run(args + ["empty.csv"]), "error: the queries file is empty")
  let conflict = "error: use only one of --query, --queries, --box or --pairs"
  assert_eq(run(args + ["queries.csv", "--query", "1,2"]), conflict)
  assert_eq(run(args + ["queries.csv", "--box", "1,2:3,4"]), conflict)
  assert_eq(run(args + ["queries.csv", "--pairs", "1"]), conflict)
  assert_eq(
    run(args + ["queries.csv", "--k", "1", "--radius", "1"]),
    "error: use only one of --k and --radius",
  )
}

///|
test "query modes and their option conflicts are checked in both argument orders" {
  let base = ["--points", "cities.csv", "--label", "city"]
  let modes = [
    ["--query", "1,2"],
    ["--queries", "queries.csv"],
    ["--box", "0,0:1,2"],
    ["--pairs", "1"],
  ]
  for i in 0..<modes.length() {
    for j in 0..<modes.length() {
      if i != j {
        assert_eq(
          run(base + modes[i] + modes[j]),
          "error: use only one of --query, --queries, --box or --pairs",
        )
      }
    }
  }
  for args in [modes[0], modes[1]] {
    for
      options in [["--k", "1", "--radius", "1"], ["--radius", "1", "--k", "1"]] {
      assert_eq(
        run(base + args + options),
        "error: use only one of --k and --radius",
      )
    }
  }
  for args in [modes[2], modes[3]] {
    for options in [["--k", "1"], ["--radius", "1"]] {
      assert_eq(
        run(base + args + options),
        "error: --k and --radius are only valid with --query or --queries",
      )
    }
  }
}

///|
test "empty points CSV and header-only dimensions are reported consistently" {
  assert_eq(
    run(["--points", "empty.csv", "--query", "1,2"]),
    "error: the points file is empty",
  )
  let args = ["--points", "header.csv"]
  assert_eq(
    run(args + ["--query", "1,2"]),
    "0 nearest of 0 points (L2)\nrank  label  distance\n",
  )
  assert_eq(
    run(args + ["--query", "1,2", "--radius", "1"]),
    "0 of 0 points within 1 (L2)\n",
  )
  assert_eq(run(args + ["--box", "1,2:3,4"]), "0 of 0 points inside the box\n")
  assert_eq(run(args + ["--box", "3,4:1,2"]), "error: --box needs lo <= hi")
  assert_eq(
    run(args + ["--query", "1"]),
    "error: --query needs 2 coordinates (lon,lat)",
  )
  assert_eq(
    run(args + ["--queries", "wrong_dim.csv"]),
    "error: --queries line 3: expected 2 coordinates, got 1",
  )
  assert_eq(
    run(args + ["--query", "1,2", "--k", "0"]),
    "error: --k must be at least 1",
  )
  assert_eq(
    run(args + ["--queries", "queries.csv", "--radius", "-1"]),
    "error: --radius needs r >= 0",
  )
}

///|
test "reading a table selects columns" {
  let t = @cli.read_table(cities, ["lat"], Some("city"))
  inspect(t.points.dim, content="1")
  debug_inspect(
    t.labels,
    content=(
      #|["Beijing", "Tianjin", "Shijiazhuang", "Qingdao", "Weihai", "Yantai"]
    ),
  )
}

///|
test "reordered coordinates preserve quoted CSV labels in text output" {
  assert_eq(
    run([
      "--points", "quoted.csv", "--label", "name", "--cols", "y,x", "--query", "8,2",
    ]),
    "1 nearest of 2 points (L2)\nrank  label       distance\n1     A, \"North\"  0\n",
  )
}

///|
test "column projection preserves first matches and explicit duplicates" {
  let csv = "tag,x,tag,x\r\n7,2,8,3\r\n"
  let explicit = @cli.read_table(csv, ["x", "tag", "x"], Some("tag"))
  assert_eq(explicit.columns, ["x", "tag", "x"])
  assert_eq(explicit.labels, ["7"])
  assert_eq(explicit.points.coords, [2.0, 7.0, 2.0])
  let implicit = @cli.read_table(csv, [], Some("tag"))
  assert_eq(implicit.columns, ["x", "tag", "x"])
  assert_eq(implicit.labels, ["7"])
  assert_eq(implicit.points.coords, [2.0, 8.0, 3.0])
  assert_eq(
    run([
      "--points", "quoted.csv", "--cols", "missing-column", "--label", "missing-label",
      "--query", "8,2",
    ]),
    "error: no column named missing-label",
  )
}

///|
test "point and query CSV diagnostics count blank lines differently" {
  assert_eq(
    run(["--points", "bad_points.csv", "--query", "1,2"]),
    "error: line 3: \"west\" in column y is not a number",
  )
  assert_eq(
    run(["--points", "header.csv", "--queries", "bad_queries.csv"]),
    "error: --queries line 4: \"west\" is not a number",
  )
}

///|
test "CSV coordinate diagnostics preserve error priority" {
  assert_eq(
    run(["--points", "mixed_points.csv", "--query", "1,2"]),
    "error: line 3: \"west\" in column y is not a number",
  )
  assert_eq(
    run(["--points", "header.csv", "--queries", "mixed_queries.csv"]),
    "error: --queries line 2: coordinates must be finite",
  )
  assert_eq(
    run(["--points", "header.csv", "--queries", "bad_query_width.csv"]),
    "error: --queries line 3: expected 2 coordinates, got 1",
  )
}

///|
test "non-finite inline coordinates get coordinate errors" {
  let args = ["--points", "cities.csv", "--label", "city"]
  for value in ["nan", "inf", "-inf"] {
    let q = "121.5,\{value}"
    assert_eq(
      run(args + ["--query", q]),
      "error: --query: coordinates must be finite",
    )
    assert_eq(
      run(args + ["--query", q, "--radius", "0"]),
      "error: --query: coordinates must be finite",
    )
    assert_eq(
      run(args + ["--box", "120,36:123,\{value}"]),
      "error: --box: coordinates must be finite",
    )
  }
}

///|
test "boxsize supports periodic nearest, radius, seam box, pairs and errors" {
  inspect(
    run([
      "--points", "torus.csv", "--label", "label", "--boxsize", "8", "--query", "7.875,0.25",
      "--k", "2", "--metric", "l1",
    ]),
    content=(
      #|2 nearest of 4 points (L1)
      #|rank  label  distance
      #|1     b      0.125
      #|2     a      0.375
      #|
    ),
  )
  inspect(
    run([
      "--points", "torus.csv", "--label", "label", "--boxsize", "8,8", "--query",
      "-0.25,0.25", "--radius", "0.5",
    ]),
    content=(
      #|2 of 4 points within 0.5 (L2)
      #|a      0.5
      #|b      0
      #|
    ),
  )
  inspect(
    run([
      "--points", "torus.csv", "--label", "label", "--boxsize", "8", "--box", "7.5,7.0:0.5,0.5",
    ]),
    content=(
      #|3 of 4 points inside the box
      #|a
      #|b
      #|d
      #|
    ),
  )
  inspect(
    run([
      "--points", "torus.csv", "--label", "label", "--boxsize", "8", "--pairs", "0.5",
      "--metric", "linf",
    ]),
    content=(
      #|1 pairs within 0.5 (Linf) among 4 points
      #|a	b	0.5
      #|
    ),
  )
  inspect(
    run([
      "--points", "cities15.csv", "--label", "city", "--boxsize", "360,180", "--query",
      "481.5,37.5", "--k", "3", "--metric", "l1",
    ]),
    content=(
      #|3 nearest of 15 points (L1)
      #|rank  label         distance
      #|1     Yantai        0.09
      #|2     Weihai        0.63
      #|3     Dalian        1.52
      #|
    ),
  )
  assert_eq(
    run([
      "--points", "torus.csv", "--label", "label", "--boxsize", "0", "--query", "0,0",
    ]),
    "error: boxsize must be positive and finite",
  )
  assert_eq(
    run([
      "--points", "torus.csv", "--label", "label", "--boxsize", "8,8,8", "--query",
      "0,0",
    ]),
    "error: --boxsize needs one length or 2 lengths",
  )
  assert_eq(
    run([
      "--points", "torus.csv", "--label", "label", "--boxsize", "7.5", "--query",
      "0,0",
    ]),
    "error: point 1, dimension 0 must be in [0, 7.5)",
  )
  assert_eq(
    run([
      "--points", "torus.csv", "--label", "label", "--boxsize", "8", "--box", "8,0:1,1",
    ]),
    "error: box dimension 0 needs lo in [0, 8) and hi in [0, 8]",
  )
}

///|
test "header-only CSV without boxsize preserves read_table dim and query outputs" {
  let table = @cli.read_table("lon,lat\r\n \n", [], None)
  assert_eq(table.points.n, 0)
  assert_eq(table.points.dim, 0)
  assert_eq(table.columns, ["lon", "lat"])

  let args = ["--points", "header.csv", "--cols", "lat,lon"]
  assert_eq(
    run(args + ["--query", "1,2", "--k", "2"]),
    "0 nearest of 0 points (L2)\nrank  label  distance\n",
  )
  assert_eq(
    run(args + ["--query", "1,2", "--radius", "0"]),
    "0 of 0 points within 0 (L2)\n",
  )
  assert_eq(run(args + ["--box", "1,2:3,4"]), "0 of 0 points inside the box\n")
  assert_eq(run(args + ["--box", "1,4:3,2"]), "error: --box needs lo <= hi")
  assert_eq(
    run(args + ["--pairs", "1"]),
    "0 pairs within 1 (L2) among 0 points\n",
  )
}

///|
test "misspelling radius cannot silently select nearest" {
  assert_eq(
    run(["--points", "cities.csv", "--query", "1,2", "--raduis", "2"]),
    "error: unknown option --raduis",
  )
  assert_eq(run(["--query", "--json"]), "error: --query requires a value")
}

///|
test "UTF-8 BOM is not part of the first column name" {
  let t = @cli.read_table("\uFEFF\"id\",x\nA,3", ["x"], Some("id"))
  assert_eq(t.labels, ["A"])
  assert_eq(t.points.at(0, 0), 3.0)
}

///|
test "unfinished quotes cannot turn malformed input into valid points or queries" {
  for
    args in [
      ["--points", "bad", "--query", "1"],
      ["--points", "ok", "--queries", "bad_query"],
    ] {
    let message = @cli.run(args, path => {
      match path {
        "bad" => "x\n\"3"
        "bad_query" => "\"3"
        _ => "x\n1"
      }
    }) catch {
      @cli.Usage(msg) => msg
    }
    assert_eq(message, "unclosed CSV quote")
  }
}

///|
test "undecodable files are reported as an encoding problem" {
  // A GBK file: unknown column, garbled label. UTF-16: every second byte is 0.
  let files = [
    ("\u{FFFD}\u{FFFD},x,y\na,0,0\n", "city"),
    ("city,x,y\n\u{FFFD}\u{FFFD},0,0\n", "city"),
    ("c\u{0}i\u{0},\u{0}x\u{0}\n0,0\n", "x"),
  ]
  for file in files {
    let (text, label) = file
    let message = @cli.run(
      ["--points", "p.csv", "--label", label, "--query", "0,0"],
      _ => text,
    ) catch {
      @cli.Usage(message) => message
    }
    inspect(
      message,
      content=(
        #|p.csv is not UTF-8 text; in Excel, save it as "CSV UTF-8 (Comma delimited)"
      ),
    )
  }
  // Undecodable text in a column the query does not use is harmless.
  let out = @cli.run(
    ["--points", "p.csv", "--cols", "x,y", "--query", "0,0", "--k", "1"],
    _ => "note,x,y\n\u{FFFD},0,0\n",
  )
  assert_false(out.contains("error"))
}
