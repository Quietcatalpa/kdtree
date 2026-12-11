///|
const DEFAULT_EPS : Double = 0.25

///|
const DEFAULT_MIN_SAMPLES : Int32 = 5

///|
let usage : String =
  #|usage: dbscan [--eps R] [--min-samples K] [--metric l1|l2|linf] [--csv] [--help]
  #|
  #|Runs deterministic DBSCAN on two seeded half-moons plus 20 background noise points
  #|using @kdtree.KdTree::radius_many.
  #|
  #|  --eps R           Neighborhood radius (default: 0.25)
  #|  --min-samples K   Minimum neighbors to form a core point (default: 5)
  #|  --metric NAME     Distance metric: l1, l2 or linf (default: l2)
  #|  --csv             Print per-point index,x,y,cluster CSV rows
  #|  --help, -h        Show this help message

///|
priv struct CliConfig {
  eps : Double
  min_samples : Int32
  metric : @kdtree.Metric
  csv : Bool
}

///|
fn next_flag_value(
  argv : Array[String],
  index : Int32,
  flag : String,
) -> String raise DbscanError {
  if index + 1 >= argv.length() {
    raise InvalidParam("\{flag} requires a value")
  }
  argv[index + 1]
}

///|
fn parse_metric(raw : String) -> @kdtree.Metric raise DbscanError {
  match raw {
    "l1" | "manhattan" => Manhattan
    "l2" | "euclidean" => Euclidean
    "linf" | "chebyshev" => Chebyshev
    other => raise InvalidParam("unknown metric \{other}; use l1, l2 or linf")
  }
}

///|
fn parse_cli_args(argv : Array[String]) -> CliConfig? raise DbscanError {
  let mut eps = DEFAULT_EPS
  let mut min_samples = DEFAULT_MIN_SAMPLES
  let mut metric = @kdtree.Metric::Euclidean
  let mut csv = false
  let mut i = 0
  while i < argv.length() {
    match argv[i] {
      "--help" | "-h" => return None
      "--csv" => {
        csv = true
        i += 1
      }
      "--eps" => {
        let raw = next_flag_value(argv, i, "--eps")
        eps = @string.parse_double(raw) catch {
          _ => raise InvalidParam("--eps must be a number, got \"\{raw}\"")
        }
        i += 2
      }
      "--min-samples" => {
        let raw = next_flag_value(argv, i, "--min-samples")
        min_samples = @string.parse_int(raw) catch {
          _ =>
            raise InvalidParam(
              "--min-samples must be an integer, got \"\{raw}\"",
            )
        }
        i += 2
      }
      "--metric" => {
        metric = parse_metric(next_flag_value(argv, i, "--metric"))
        i += 2
      }
      other => raise InvalidParam("unexpected argument \"\{other}\"\n" + usage)
    }
  }
  validate_params(eps, min_samples)
  Some({ eps, min_samples, metric, csv, })
}

///|
fn run_cli(argv : Array[String]) -> String raise DbscanError {
  let config = match parse_cli_args(argv) {
    Some(cfg) => cfg
    None => return usage
  }
  let points = default_dataset()
  let result = dbscan(
    points,
    config.eps,
    config.min_samples,
    metric=config.metric,
  )
  if config.csv {
    format_csv(points, result)
  } else {
    format_summary(result, config.eps, config.min_samples, config.metric)
  }
}
