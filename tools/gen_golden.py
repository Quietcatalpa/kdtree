"""Generate the SciPy golden JSON fixtures and MoonBit test sources."""

from golden_cli import write_cli_goldens, write_quickstart_golden
from golden_common import GOLDEN
from golden_count_neighbors import write_count_neighbors_goldens
from golden_dbscan import write_dbscan_goldens
from golden_numeric import (
    write_boundary_goldens,
    write_distance_goldens,
    write_traversal_goldens,
)
from golden_regular import write_regular_goldens
from golden_periodic import write_periodic_goldens
from golden_random import write_random_goldens


def main():
    GOLDEN.mkdir(parents=True, exist_ok=True)
    total = (
        write_regular_goldens()
        + write_traversal_goldens()
        + write_boundary_goldens()
        + write_distance_goldens()
        + write_cli_goldens()
        + write_quickstart_golden()
        + write_count_neighbors_goldens()
        + write_periodic_goldens()
        + write_random_goldens()
        + write_dbscan_goldens()
    )
    print(f"{total} golden tests total")


if __name__ == "__main__":
    main()
