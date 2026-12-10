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
  if path == "cities.csv" {
    cities
  } else {
    fail("no such file")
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
      #|              [--metric l1|l2|linf] [--leaf-size N]
      #|              (--query X,Y [--k K | --radius R] | --box LO,LO:HI,HI | --pairs R)
      #|
      #|FILE is a CSV file with a header line. Coordinates are taken from the
      #|numeric columns named in --cols (default: every column except --label).
    ),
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
