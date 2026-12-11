///|
const DEFAULT_MOON_POINTS : Int32 = 300

///|
const DEFAULT_MOON_NOISE : Double = 0.16

///|
const DEFAULT_MOON_SEED : UInt64 = 2026UL

///|
const DEFAULT_OUTLIER_COUNT : Int32 = 20

///|
const OUTLIER_X_MIN : Double = -1.4

///|
const OUTLIER_X_MAX : Double = 2.4

///|
const OUTLIER_Y_MIN : Double = -0.9

///|
const OUTLIER_Y_MAX : Double = 1.4

///|
/// Builds the default seeded dataset: 300 two-moon points from `examples/moons`
/// followed by 20 uniform background noise points.
fn default_dataset() -> @kdtree.Points raise DbscanError {
  let (rows, _) = @moons.moons(
    DEFAULT_MOON_POINTS,
    DEFAULT_MOON_NOISE,
    DEFAULT_MOON_SEED,
  )
  let rng = @random.Rand::chacha8(seed=b"kdtree-dbscan-noise-pts-20261211")
  let x_span = OUTLIER_X_MAX - OUTLIER_X_MIN
  let y_span = OUTLIER_Y_MAX - OUTLIER_Y_MIN
  for _ in 0..<DEFAULT_OUTLIER_COUNT {
    let x = OUTLIER_X_MIN + rng.double() * x_span
    let y = OUTLIER_Y_MIN + rng.double() * y_span
    rows.push([x, y])
  }
  @kdtree.Points::from_rows(rows) catch {
    e => raise TreeError(e)
  }
}
