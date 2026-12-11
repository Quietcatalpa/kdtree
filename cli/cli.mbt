// Command-line front end. `run` takes the arguments and a file reader and
// returns the text to print, so it can be tested without a file system.
//
//   kdtree --points FILE [--cols x,y] [--label name] [--metric l1|l2|linf]
//          [--leaf-size N] [--boxsize L[,L...]] [--json]
//          ((--query x,y | --queries FILE) [--k K | --radius R]
//           | --box lo,lo:hi,hi | --pairs R)

///|
/// A problem with the command line or the input file.
pub(all) suberror CliError {
  Usage(String)
}

///|
/// The command-line help text.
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
    let points = if table.points.n == 0 && boxsize is Some(_) {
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
/// Runs the command. `argv` excludes the program name; `read_file` returns
/// the contents of a path.
pub fn run(
  argv : Array[String],
  read_file : (String) -> String raise,
) -> String raise CliError {
  let command = match parse_args(argv) {
    Some(command) => command
    None => return usage
  }
  let text = read_input(command.points_path, read_file)
  let table = read_table(text, command.columns, command.label)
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
