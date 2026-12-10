///|
/// k-nearest-neighbour classification of two half-moons; see
/// examples/moons for the code.
fn main {
  for k in [1, 5, 15] {
    let (acc, cm) = @moons.evaluate(k) catch { _ => panic() }
    println(
      "k = \{k}: accuracy \{acc}  confusion [\{cm[0][0]}, \{cm[0][1]}] [\{cm[1][0]}, \{cm[1][1]}]",
    )
  }
}
