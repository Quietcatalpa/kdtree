///|
priv enum OutputFormat {
  PlainText
  JsonOutput
}

///|
priv enum QuerySource {
  Inline(String)
  FromFile(String)
}

///|
priv enum SearchRequest {
  Nearest(QuerySource, String?)
  Radius(QuerySource, String)
  Box(String)
  Pairs(String)
}

///|
priv struct Command {
  points_path : String
  columns : Array[String]
  label : String?
  metric : @kdtree.Metric
  leaf_size : String?
  boxsize : String?
  format : OutputFormat
  request : SearchRequest
}

///|
fn scan_flags(
  argv : Array[String],
) -> (Map[String, String], OutputFormat)? raise CliError {
  let opts : Map[String, String] = Map([])
  let mut format = PlainText
  let mut i = 0
  while i < argv.length() {
    let a = argv[i]
    if a == "--help" || a == "-h" {
      return None
    }
    if a == "--json" {
      format = JsonOutput
      i += 1
      continue
    }
    if !a.has_prefix("--") || i + 1 >= argv.length() {
      raise Usage("unexpected argument \"\{a}\"\n" + usage)
    }
    let key = a.clamped_view(start=2).to_owned()
    guard [
      "points", "cols", "label", "metric", "leaf-size", "boxsize", "query", "queries",
      "box", "pairs", "k", "radius",
    ].contains(key) else {
      raise Usage("unknown option \{a}")
    }
    if argv[i + 1].has_prefix("--") || argv[i + 1] == "-h" {
      raise Usage("\{a} requires a value")
    }
    opts[key] = argv[i + 1]
    i = i + 2
  }
  Some((opts, format))
}

///|
fn parse_request(opts : Map[String, String]) -> SearchRequest raise CliError {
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
  match mode {
    "box" => Box(opts["box"])
    "pairs" => Pairs(opts["pairs"])
    _ => {
      let source = if mode == "queries" {
        FromFile(opts["queries"])
      } else {
        Inline(opts["query"])
      }
      match opts.get("radius") {
        Some(radius) => Radius(source, radius)
        None => Nearest(source, opts.get("k"))
      }
    }
  }
}

///|
fn parse_args(argv : Array[String]) -> Command? raise CliError {
  let (opts, format) = match scan_flags(argv) {
    Some(scanned) => scanned
    None => return None
  }
  let points_path = match opts.get("points") {
    Some(path) => path
    None => raise Usage("--points is required\n" + usage)
  }
  let request = parse_request(opts)
  let metric = match opts.get("metric").unwrap_or("l2") {
    "l1" | "manhattan" => @kdtree.Metric::Manhattan
    "l2" | "euclidean" => Euclidean
    "linf" | "chebyshev" => Chebyshev
    m => raise Usage("unknown metric \{m}; use l1, l2 or linf")
  }
  let columns = match opts.get("cols") {
    Some(c) => c.split(",").map(v => v.to_owned()).collect()
    None => []
  }
  Some({
    points_path,
    columns,
    label: opts.get("label"),
    metric,
    leaf_size: opts.get("leaf-size"),
    boxsize: opts.get("boxsize"),
    format,
    request,
  })
}
