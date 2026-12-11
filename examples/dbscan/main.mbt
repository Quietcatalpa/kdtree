///|
/// `moon run --frozen examples/dbscan`
fn main {
  let all = @env.args()
  // drop the program path (and the script path under node)
  let mut start = 1
  if all.length() > 1 &&
    (all[1].has_suffix(".js") || all[1].has_suffix(".wasm")) {
    start = 2
  }
  let argv = all[start:].to_owned()
  let out = run_cli(argv) catch { e => format_error(e) }
  println(out.trim_end(chars="\n").to_owned())
}
