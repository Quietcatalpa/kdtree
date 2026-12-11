// Command-line front end. `run` takes the arguments and a file reader and
// returns the text to print, so it can be tested without a file system.
//
//   kdtree --points FILE [--cols x,y] [--label name] [--metric l1|l2|linf]
//          [--leaf-size N] [--json]
//          ((--query x,y | --queries FILE) [--k K | --radius R]
//           | --box lo,lo:hi,hi | --pairs R)

///|
/// A problem with the command line or the input file.
pub(all) suberror CliError {
  Usage(String)
}

///|
pub let usage : String =
  #|usage: kdtree --points FILE [--cols x,y] [--label NAME]
  #|              [--metric l1|l2|linf] [--leaf-size N] [--json]
  #|              ((--query X,Y | --queries FILE) [--k K | --radius R]
  #|               | --box LO,LO:HI,HI | --pairs R)
  #|
  #|--points reads a CSV with a header line. --cols selects numeric columns
  #|(default: every column except --label).
  #|--queries reads a CSV without a header, one query per row, in coordinate
  #|column order.
  #|--json prints one JSON object with results and search statistics.

///|
/// Splits one CSV line, honouring double quotes.
fn split_line(line : String) -> Array[String] {
  let out : Array[String] = []
  let cur = StringBuilder()
  let mut quoted = false
  let chars = line.iter().collect()
  let mut k = 0
  while k < chars.length() {
    let c = chars[k]
    if quoted {
      if c == '"' {
        if k + 1 < chars.length() && chars[k + 1] == '"' {
          cur.write_char('"')
          k = k + 1
        } else {
          quoted = false
        }
      } else {
        cur.write_char(c)
      }
    } else if c == '"' {
      quoted = true
    } else if c == ',' {
      out.push(cur.to_string().trim().to_owned())
      cur.reset()
    } else {
      cur.write_char(c)
    }
    k = k + 1
  }
  out.push(cur.to_string().trim().to_owned())
  out
}

///|
/// Points read from a CSV file, with optional labels.
pub struct Table {
  points : @kdtree.Points
  labels : Array[String]
  columns : Array[String]
}

///|
/// Parses the CSV text: `cols` selects coordinate columns (all non-label
/// columns when empty), `label` names a text column used in the output.
pub fn read_table(
  text : String,
  cols : Array[String],
  label : String?,
) -> Table raise CliError {
  let lines : Array[String] = []
  for l in text.split("\n") {
    let s = l.trim_end(chars="\r").to_owned()
    if s.trim().length() > 0 {
      lines.push(s)
    }
  }
  if lines.length() == 0 {
    raise Usage("the points file is empty")
  }
  let header = split_line(lines[0])
  let find = (name : String) => {
    for i in 0..<header.length() {
      if header[i] == name {
        return Some(i)
      }
    }
    None
  }
  let label_idx = match label {
    Some(name) =>
      match find(name) {
        Some(i) => Some(i)
        None => raise Usage("no column named \{name}")
      }
    None => None
  }
  let coord_idx : Array[Int32] = []
  let coord_names : Array[String] = []
  if cols.length() > 0 {
    for c in cols {
      match find(c) {
        Some(i) => {
          coord_idx.push(i)
          coord_names.push(c)
        }
        None => raise Usage("no column named \{c}")
      }
    }
  } else {
    for i in 0..<header.length() {
      if label_idx != Some(i) {
        coord_idx.push(i)
        coord_names.push(header[i])
      }
    }
  }
  let rows : Array[Array[Double]] = []
  let labels : Array[String] = []
  for r in 1..<lines.length() {
    let cells = split_line(lines[r])
    if cells.length() != header.length() {
      raise Usage(
        "line \{r + 1} has \{cells.length()} fields, expected \{header.length()}",
      )
    }
    rows.push(
      coord_idx.map(i => {
        @string.parse_double(cells[i]) catch {
          _ =>
            raise Usage(
              "line \{r + 1}: \"\{cells[i]}\" in column \{header[i]} is not a number",
            )
        }
      }),
    )
    labels.push(
      match label_idx {
        Some(i) => cells[i]
        None => "\{r - 1}"
      },
    )
  }
  let points = @kdtree.Points::from_rows(rows) catch {
    _ => raise Usage("coordinates must be finite numbers")
  }
  { points, labels, columns: coord_names, }
}

///|
fn parse_vector(s : String, what : String) -> FixedArray[Double] raise CliError {
  let parts = s.split(",").collect()
  FixedArray::makei(parts.length(), i => {
    let x = @string.parse_double(parts[i]) catch {
      _ => raise Usage("\{what}: \"\{parts[i]}\" is not a number")
    }
    if x.is_nan() || x.is_inf() {
      raise Usage("\{what}: coordinates must be finite")
    }
    x
  })
}

///|
fn read_queries(
  text : String,
  dim : Int32,
) -> Array[FixedArray[Double]] raise CliError {
  let queries = []
  let mut line_no = 0
  for line in text.split("\n") {
    line_no = line_no + 1
    if line.trim().length() == 0 {
      continue
    }
    let cells = split_line(line.to_owned())
    if cells.length() != dim {
      raise Usage(
        "--queries line \{line_no}: expected \{dim} coordinates, got \{cells.length()}",
      )
    }
    let q = FixedArray::makei(dim, i => {
      let x = @string.parse_double(cells[i]) catch {
        _ =>
          raise Usage(
            "--queries line \{line_no}: \"\{cells[i]}\" is not a number",
          )
      }
      if x.is_nan() || x.is_inf() {
        raise Usage("--queries line \{line_no}: coordinates must be finite")
      }
      x
    })
    queries.push(q)
  }
  if queries.is_empty() {
    raise Usage("the queries file is empty")
  }
  queries
}

///|
fn fmt(x : Double) -> String {
  // six significant decimals are plenty for a table
  let r = (x * 1000000.0).round() / 1000000.0
  r.to_string()
}

///|
fn pad(s : String, w : Int32) -> String {
  if s.length() >= w {
    s
  } else {
    s + " ".repeat(w - s.length())
  }
}

///|
fn write_query_heading(out : StringBuilder, i : Int32) -> Unit {
  if i > 0 {
    out.write_string("\n")
  }
  out.write_string("query \{i + 1}\n")
}

///|
fn Table::json_output(
  self : Table,
  mode : String,
  fields : Map[String, Json],
) -> String {
  let doc : Map[String, Json] = {
    "mode": Json::string(mode),
    "columns": @json.to_json(self.columns),
    "point_count": @json.to_json(self.points.n),
  }
  for key, value in fields {
    doc[key] = value
  }
  Json::object(doc).stringify()
}

///|
fn Table::neighbor_json(self : Table, index : Int32, distance : Double) -> Json {
  { "index": index, "label": self.labels[index], "distance": distance }
}

///|
fn stats_json(stats : @kdtree.SearchStats) -> Json {
  {
    "nodes_visited": stats.nodes_visited,
    "distance_evals": stats.distance_evals,
  }
}

///|
fn query_json(
  q : FixedArray[Double],
  neighbors : Array[Json],
  stats : @kdtree.SearchStats,
) -> Json {
  { "query": q, "neighbors": neighbors, "stats": stats_json(stats) }
}

///|
fn json_integer(value : Int64) -> Json {
  // Keep the exact decimal digits of the 64-bit total as a JSON number.
  Json::number(value.to_double(), repr=value.to_string())
}

///|
/// Runs the command. `argv` excludes the program name; `read_file` returns
/// the contents of a path.
pub fn run(
  argv : Array[String],
  read_file : (String) -> String raise,
) -> String raise CliError {
  let opts : Map[String, String] = Map([])
  let mut json_output = false
  let mut i = 0
  while i < argv.length() {
    let a = argv[i]
    if a == "--help" || a == "-h" {
      return usage
    }
    if a == "--json" {
      json_output = true
      i += 1
      continue
    }
    if !a.has_prefix("--") || i + 1 >= argv.length() {
      raise Usage("unexpected argument \"\{a}\"\n" + usage)
    }
    opts[a.clamped_view(start=2).to_owned()] = argv[i + 1]
    i = i + 2
  }
  let path = match opts.get("points") {
    Some(p) => p
    None => raise Usage("--points is required\n" + usage)
  }
  let modes = ["query", "queries", "box", "pairs"].filter(mode => {
    opts.contains(mode)
  })
  if modes.length() != 1 {
    let flags = "--query, --queries, --box or --pairs"
    if modes.is_empty() {
      raise Usage("one of " + flags + " is required\n" + usage)
    }
    raise Usage("use only one of " + flags)
  }
  let mode = modes[0]
  let has_k = opts.contains("k")
  let has_radius = opts.contains("radius")
  if mode == "box" || mode == "pairs" {
    if has_k || has_radius {
      raise Usage("--k and --radius are only valid with --query or --queries")
    }
  } else if has_k && has_radius {
    raise Usage("use only one of --k and --radius")
  }
  let metric = match opts.get("metric").unwrap_or("l2") {
    "l1" | "manhattan" => @kdtree.Metric::Manhattan
    "l2" | "euclidean" => Euclidean
    "linf" | "chebyshev" => Chebyshev
    m => raise Usage("unknown metric \{m}; use l1, l2 or linf")
  }
  let cols = match opts.get("cols") {
    Some(c) => c.split(",").map(v => v.to_owned()).collect()
    None => []
  }
  let text = read_file(path) catch { _ => raise Usage("cannot read \{path}") }
  let table = read_table(text, cols, opts.get("label"))
  let leaf = match opts.get("leaf-size") {
    Some(s) =>
      @string.parse_int(s) catch {
        _ => raise Usage("--leaf-size must be an integer")
      }
    None => 16
  }
  let tree = @kdtree.KdTree::new(table.points, leaf_size=leaf) catch {
    _ => raise Usage("--leaf-size must be at least 1")
  }
  let out = StringBuilder()
  let metric_name = match metric {
    Manhattan => "L1"
    Euclidean => "L2"
    Chebyshev => "Linf"
  }
  let json_metric = Json::string(metric_name.to_lower())
  let dim = table.columns.length()
  // A header-only table still describes its query columns, but its empty
  // library point set has dimension zero.
  let search_vector : (FixedArray[Double]) -> FixedArray[Double] = q => {
    if table.points.n == 0 {
      []
    } else {
      q
    }
  }
  if opts.get("pairs") is Some(rs) {
    let r = @string.parse_double(rs) catch {
      _ => raise Usage("--pairs needs a number")
    }
    let (pairs, stats) = tree.pairs_within_with_stats(r, metric~) catch {
      _ => raise Usage("--pairs needs r >= 0")
    }
    if json_output {
      let pairs = pairs.map(p => {
        let (i, j) = p
        let distance = metric.distance(
          table.points.point(i),
          table.points.point(j),
        )
        (
          {
            "indices": [i, j],
            "labels": [table.labels[i], table.labels[j]],
            "distance": distance,
          } : Json)
      })
      let search_stats : Json = {
        "nodes_visited": json_integer(stats.nodes_visited),
        "distance_evals": json_integer(stats.distance_evals),
      }
      return table.json_output("pairs", {
        "metric": json_metric,
        "radius": @json.to_json(r),
        "pairs": Json::array(pairs),
        "stats": search_stats,
      })
    }
    out.write_string(
      "\{pairs.length()} pairs within \{rs} (\{metric_name}) among \{table.points.n} points\n",
    )
    for p in pairs {
      let d = metric.distance(table.points.point(p.0), table.points.point(p.1))
      out.write_string(
        "\{table.labels[p.0]}\t\{table.labels[p.1]}\t\{fmt(d)}\n",
      )
    }
    return out.to_string()
  }
  if opts.get("box") is Some(b) {
    let corners = b.split(":").map(v => v.to_owned()).collect()
    if corners.length() != 2 {
      raise Usage("--box expects LO,LO:HI,HI")
    }
    let lo = parse_vector(corners[0], "--box")
    let hi = parse_vector(corners[1], "--box")
    if lo.length() != dim || hi.length() != dim {
      raise Usage("--box needs \{dim} coordinates per corner")
    }
    if table.points.n == 0 {
      for j in 0..<dim {
        if lo[j] > hi[j] {
          raise Usage("--box needs lo <= hi")
        }
      }
    }
    let (found, stats) = tree.within_box_with_stats(
      search_vector(lo),
      search_vector(hi),
    ) catch {
      _ => raise Usage("--box needs lo <= hi")
    }
    if json_output {
      let neighbors = found.map(index => {
        ({ "index": index, "label": table.labels[index] } : Json)
      })
      return table.json_output("box", {
        "lo": @json.to_json(lo),
        "hi": @json.to_json(hi),
        "neighbors": Json::array(neighbors),
        "stats": stats_json(stats),
      })
    }
    out.write_string(
      "\{found.length()} of \{table.points.n} points inside the box\n",
    )
    for idx in found {
      out.write_string("\{table.labels[idx]}\n")
    }
    return out.to_string()
  }
  let batch = mode == "queries"
  let queries = match opts.get("queries") {
    Some(p) => {
      let text = read_file(p) catch { _ => raise Usage("cannot read \{p}") }
      read_queries(text, dim)
    }
    None => {
      let q = parse_vector(opts["query"], "--query")
      if q.length() != dim {
        raise Usage(
          "--query needs \{dim} coordinates (\{table.columns.join(",")})",
        )
      }
      [q]
    }
  }
  let mut w = 7
  for l in table.labels {
    if l.length() + 2 > w {
      w = l.length() + 2
    }
  }
  if opts.get("radius") is Some(rs) {
    let r = @string.parse_double(rs) catch {
      _ => raise Usage("--radius needs a number")
    }
    let results = queries.map(q => {
      tree.within_radius_with_stats(search_vector(q), r, metric~)
    }) catch {
      _ => raise Usage("--radius needs r >= 0")
    }
    if json_output {
      let rows = Array::makei(results.length(), i => {
        let (found, stats) = results[i]
        let q = queries[i]
        let neighbors = found.map(index => {
          table.neighbor_json(
            index,
            metric.distance(table.points.point(index), q),
          )
        })
        query_json(q, neighbors, stats)
      })
      return table.json_output("radius", {
        "metric": json_metric,
        "radius": @json.to_json(r),
        "queries": Json::array(rows),
      })
    }
    for i, result in results {
      let (found, _) = result
      if batch {
        write_query_heading(out, i)
      }
      out.write_string(
        "\{found.length()} of \{table.points.n} points within \{rs} (\{metric_name})\n",
      )
      for idx in found {
        let d = metric.distance(table.points.point(idx), queries[i])
        out.write_string("\{pad(table.labels[idx], w)}\{fmt(d)}\n")
      }
    }
    return out.to_string()
  }
  let k = match opts.get("k") {
    Some(s) =>
      @string.parse_int(s) catch {
        _ => raise Usage("--k must be an integer")
      }
    None => 1
  }
  let results = queries.map(q => {
    tree.knn_with_stats(search_vector(q), k, metric~)
  }) catch {
    _ => raise Usage("--k must be at least 1")
  }
  if json_output {
    let rows = Array::makei(results.length(), i => {
      let (found, stats) = results[i]
      let neighbors = found.map(nb => table.neighbor_json(nb.index, nb.distance))
      query_json(queries[i], neighbors, stats)
    })
    return table.json_output("nearest", {
      "metric": json_metric,
      "k": @json.to_json(k),
      "queries": Json::array(rows),
    })
  }
  for i, result in results {
    let (nn, _) = result
    if batch {
      write_query_heading(out, i)
    }
    out.write_string(
      "\{nn.length()} nearest of \{table.points.n} points (\{metric_name})\n",
    )
    out.write_string("rank  \{pad("label", w)}distance\n")
    for r in 0..<nn.length() {
      out.write_string(
        "\{pad((r + 1).to_string(), 6)}\{pad(table.labels[nn[r].index], w)}\{fmt(nn[r].distance)}\n",
      )
    }
  }
  out.to_string()
}
