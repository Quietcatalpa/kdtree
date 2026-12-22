// Command-line front end. `run` takes the arguments and a file reader and
// returns the text to print, so it can be tested without a file system.
//
//   kdtree --points FILE [--cols x,y] [--label name] [--metric l1|l2|linf]
//          [--leaf-size N] [--boxsize L[,L...]] [--json]
//          ((--query x,y | --queries FILE) [--k K | --radius R]
//           | --box lo,lo:hi,hi | --pairs R)

///|
/// Errors raised while parsing CLI arguments, reading CSV files, or running a query.
///
/// ```mbt check
/// test {
///   let err = try {
///     ignore(@cli.run([], _ => ""))
///     ""
///   } catch {
///     @cli.CliError::Usage(msg) => msg
///   }
///   assert_true(err.contains("--points is required"))
/// }
/// ```
pub(all) suberror CliError {
  /// Invalid command-line flags, malformed CSV input, or out-of-range query parameters.
  Usage(String)
}

///|
/// Full command-line help text printed for `--help` / `-h` and usage errors.
///
/// ```mbt check
/// test {
///   assert_true(@cli.usage.contains("usage: kdtree"))
/// }
/// ```
pub let usage : String =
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

///|
const DEFAULT_LEAF_SIZE = 16

///|
fn read_input(
  path : String,
  read_file : (String) -> String raise,
) -> String raise CliError {
  read_file(path) catch {
    _ => raise Usage("cannot read \{path}")
  }
}

///|
/// Whether `text` was read from a file in another encoding: readers replace
/// bytes they cannot decode by U+FFFD, and UTF-16 leaves NUL characters.
fn is_garbled(text : String) -> Bool {
  text.contains("\u{FFFD}") || text.contains("\u{0}")
}

///|
fn not_utf8(path : String) -> CliError {
  Usage(
    "\{path} is not UTF-8 text; in Excel, save it as \"CSV UTF-8 (Comma delimited)\"",
  )
}

///|
fn build_tree(
  command : Command,
  table : Table,
) -> @kdtree.KdTree raise CliError {
  let leaf = match command.leaf_size {
    Some(s) =>
      @string.parse_int(s) catch {
        _ => raise Usage("--leaf-size must be an integer")
      }
    None => DEFAULT_LEAF_SIZE
  }
  guard leaf >= 1 else { raise Usage("--leaf-size must be at least 1") }
  let boxsize = match command.boxsize {
    None => None
    Some(raw) => {
      let lengths = parse_vector(raw, "--boxsize")
      if lengths.length() == 1 {
        Some(@kdtree.BoxSize::Uniform(lengths[0]))
      } else {
        let dim = table.columns.length()
        guard lengths.length() == dim else {
          raise Usage("--boxsize needs one length or \{dim} lengths")
        }
        Some(@kdtree.BoxSize::PerAxis(lengths))
      }
    }
  }
  try {
    let points = if table.points.n == 0 {
      @kdtree.Points::from_rows([], empty_dim=table.columns.length())
    } else {
      table.points
    }
    @kdtree.KdTree::new(points, leaf_size=leaf, boxsize?)
  } catch {
    @kdtree.KdError::BadArgument(message) => raise Usage(message)
    _ => raise Usage("invalid --boxsize for the selected coordinates")
  }
}

///|
/// Parses CLI arguments, loads CSV inputs via `read_file`, executes the requested
/// `KdTree` query, and returns formatted plain-text or `--json` output.
///
/// Parameters:
/// - `argv`: Command-line arguments excluding the executable name.
/// - `read_file`: Callback that returns the UTF-8 contents of a file path.
///
/// Errors:
/// - `CliError::Usage` if flags are missing or invalid, if `read_file` fails,
///   if the CSV files are malformed, or if tree/query arguments are invalid.
///
/// ```mbt check
/// test {
///   let out = @cli.run(
///     ["--points", "p.csv", "--label", "name", "--query", "0,0", "--k", "1"],
///     _ => "name,x,y\na,0,0\nb,3,4\n",
///   )
///   assert_true(out.contains("1     a"))
/// }
/// ```
pub fn run(
  argv : Array[String],
  read_file : (String) -> String raise,
) -> String raise CliError {
  let command = match parse_args(argv) {
    Some(command) => command
    None => return usage
  }
  let text = read_input(command.points_path, read_file)
  let table = read_table(text, command.columns, command.label) catch {
    _ if is_garbled(text) => raise not_utf8(command.points_path)
    e => raise e
  }
  if table.labels.any(is_garbled) {
    raise not_utf8(command.points_path)
  }
  let tree = build_tree(command, table)
  let result = execute_request(
    command.request,
    command.metric,
    table,
    tree,
    read_file,
  )
  render(
    {
      labels: table.labels,
      columns: table.columns,
      point_count: table.points.n,
    },
    command.format,
    result,
  )
}
