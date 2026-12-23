# Reviewer quick start / 评审快速上手

## Request / 需求

A delivery app needs to show the three nearest parcel pickup sites to a customer at
`(2, 1)` on a grid with one unit per block. Rank sites by Manhattan distance (L1).
If distances tie, list the site that appears earlier in the CSV first.

一个配送应用要为位于 `(2, 1)` 的用户推荐最近的三个取件点。坐标以街区为单位，
按曼哈顿距离（L1）排序。同距离时，CSV 中先出现的取件点排在前面。

## Inputs / 输入

- [`points.csv`](points.csv) contains the site name (`label`) and grid coordinates (`x`, `y`)
  for six fictional pickup sites. The coordinates were made for this example and are included
  under the project's [MIT license](../../LICENSE).
- [`request.txt`](request.txt) is the single line of CLI arguments read by both scripts. It
  specifies the CSV file and label column, query `2,1`, `k = 3` and metric `l1`.

- [`points.csv`](points.csv) 包含六个虚构取件点的名称（`label`）和街区坐标（`x`、`y`）。
  坐标为本示例自编，按项目的 [MIT 许可证](../../LICENSE) 提供。
- [`request.txt`](request.txt) 是两个脚本读取的一行 CLI 参数，指定 CSV 文件、名称列、
  查询点 `2,1`、`k = 3` 和距离度量 `l1`。

## Run / 运行

1. Install MoonBit from the [official download page](https://www.moonbitlang.com/download) and
   run `moon version`. This example was verified with `moon 0.1.20261207 (454d7df 2026-12-07)`.
   On a new installation, run `moon update` once to fetch the package index.
   安装 MoonBit 并运行 `moon version`。本示例使用上述版本验证。新装的 MoonBit 先运行一次 `moon update` 获取包索引。
2. Clone the repository and enter its root. If you already have the source, open its root.
   克隆仓库并进入根目录。如果已有源码，直接进入根目录。

   ```text
   git clone https://github.com/Quietcatalpa/kdtree.git
   cd kdtree
   ```

3. Run the script for your shell. Moon fetches the project dependencies automatically.
   运行与你的终端对应的脚本，Moon 会自动下载项目依赖。

   Bash (Linux / macOS):

   ```bash
   bash examples/quickstart/run.sh
   ```

   PowerShell (Windows):

   ```powershell
   .\examples\quickstart\run.ps1
   ```

Both scripts read `request.txt` and run this CLI command from the repository root.
两个脚本都会读取 `request.txt`，并从仓库根目录运行以下 CLI 命令。

```text
moon run cmd/main -- --points examples/quickstart/points.csv --label label --query 2,1 --k 3 --metric l1
```

## Expected result / 预期结果

The CLI prints `Library`, `Depot` and `Market` in that order, at distances of
`1`, `3` and `3` blocks. `Park` is also 3 blocks away and appears after `Market`
in the CSV. The full CLI output is in [`expected_output.txt`](expected_output.txt).

CLI 依次输出 `Library`、`Depot` 和 `Market`，距离分别为 `1`、`3` 和 `3` 个街区。
`Park` 也相距 3 个街区，在 CSV 中排在 `Market` 之后。
完整输出见 [`expected_output.txt`](expected_output.txt)。

The example passes when the script exits with status 0 and prints the following line.
A comparison treats LF and CRLF line endings equivalently.
A mismatch prints the differences and exits with a nonzero status.

脚本退出码为 0 并打印下列一行即为通过。输出不一致时，脚本会打印差异并以非零状态退出。
比较时，LF 与 CRLF 换行符视为等价。

```text
OK: output matches expected_output.txt
```
