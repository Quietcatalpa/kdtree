# kdtree

[English](README.md) · [评审任务](examples/quickstart/REQUEST.md) · [更新记录](CHANGELOG.md)

纯 MoonBit 的静态 k-d 树，支持最近邻、半径、矩形范围、点对枚举和双树计数，适用于低维空间的精确查询。

## 评审快速上手

六个取货点中，离坐标 (2, 1) 最近的三个是哪几个？用曼哈顿距离模拟只能沿横纵方向走的街区，检查同距离的候选点如何排序。

安装 [MoonBit](https://www.moonbitlang.com/download)（用 `moon version --all` 检查，编译器至少为 `moonc v1.0.0-rc1`，rc2 和 rc3 均已测试），下载[仓库源码](https://github.com/Quietcatalpa/kdtree)，进入包含 `moon.mod` 的根目录。按所用终端选一组命令运行，首次运行需要联网。`moon update` 获取包索引，装好 MoonBit 后运行一次即可。

```bash
moon update
bash examples/quickstart/run.sh
```

```powershell
moon update
.\examples\quickstart\run.ps1
```

脚本把 [request.txt](examples/quickstart/request.txt) 中的参数传给命令行程序，统一换行符后，逐字比较[预期输出](examples/quickstart/expected_output.txt)。成功时显示 `OK: output matches expected_output.txt`。要查看原始结果，直接运行下方命令。

```bash
moon run cmd/main -- --points examples/quickstart/points.csv --label label --query 2,1 --k 3 --metric l1
```

Library 距离为 1，Depot 和 Market 距离都为 3，后两者按输入行号排列。

```text
3 nearest of 6 points (L1)
rank  label    distance
1     Library  1
2     Depot    3
3     Market   3
```

### 换一个输入，复核结果

把查询位置移到 (6, 1)，首位应变成 Museum，距离为 0。程序也会检查等距排序，以及从曼哈顿距离切换到欧氏距离后的结果。

安装 MoonBit、Python 3.9 以上及 Node.js 22 以上后，在仓库根目录运行以下命令。无需安装 pip 或 npm 包。

```bash
python scripts/review.py
```

出现三行 `PASS` 表示评审样例、命令行退出状态和浏览器计算入口均通过检查。程序会重新构建 [MoonBit 浏览器入口](examples/browser/browser.mbt)，再用[独立断言](scripts/review.mjs)验证结果。完整测试的运行方法见下文。无效请求打印 `error:` 并以状态码 2 退出，帮助及正常请求返回 0。

## 作为依赖安装

在自己的 MoonBit 项目根目录运行 `moon add Quietcatalpa/kdtree`。对应的已发布版本为 `0.3.2`，评审脚本请在仓库源码中运行。离线使用时，在 `moon.mod` 的 `import` 中声明 `"Quietcatalpa/kdtree@0.3.2"`，并在 `moon.work` 中列出当前项目、仓库和已缓存的 x 模块路径，详见[本地工作区配置](README.md#use-a-local-checkout-offline)。

将下列依赖合并到 `cmd/main/moon.pkg`。

```moonbit
import {
  "Quietcatalpa/kdtree" @kdtree,
}

pkgtype(kind: "executable")
```

### 最小示例

将下面的程序保存到 `cmd/main/main.mbt`，在自己的项目根目录运行 `moon run cmd/main`。

```moonbit
fn main {
  try {
    let points = @kdtree.Points::from_rows([
      [116.40, 39.90],
      [117.20, 39.13],
      [114.51, 38.04],
      [121.47, 31.23],
    ])
    let tree = @kdtree.KdTree::new(points)
    for nb in tree.knn([116.0, 39.5], 2) {
      println("index \{nb.index}  distance \{nb.distance}")
    }
  } catch {
    error => println((error : Error))
  }
}
```

运行结果如下。

```text
index 0  distance 0.565685424949241
index 1  distance 1.25574678976297
```


## 选择查询方式

`Points::from_rows` 要求各行等长，坐标有限。`KdTree::new` 的 `leaf_size` 默认为 16。支持曼哈顿距离 L1、欧氏距离 L2（默认）与切比雪夫距离 L∞。示例将经纬度当作平面坐标，若需要实际地表距离，请先选择适当的坐标投影。

| 任务 | 调用 | 边界与顺序 |
|---|---|---|
| 找 k 个最近邻 | `knn`、`knn_many` | 先按距离、再按输入索引排序。有限上界用严格小于，候选不足时只返回实际结果 |
| 查半径内点 | `within_radius`、`radius_many` | 包含边界，返回点索引。只需数量时可用 `count_within` |
| 查轴对齐区域 | `within_box` | 普通坐标系的下界不能大于上界 |
| 列出同一棵树内的点对 | `pairs_within` | 只列 i 小于 j 的组合 |
| 统计两棵树之间的点对 | `count_neighbors`、`count_neighbors_many` | 64 位累计计数。可传入未排序和重复半径，结果按输入顺序返回 |

双树计数包含距离等于半径的点对。若两边使用同一棵树，每个点和自身算一次，满足条件的不同点按两个方向各算一次。重复坐标按不同索引分别计数。两棵非空树须维度相同且周期配置一致。

### 周期边界

建树时传入 `BoxSize::Uniform(L)` 或 `BoxSize::PerAxis(lengths)`。每个输入点须位于各轴的 [0, L) 内，查询点越界时自动折回。例如在长度为 8 的轴上，0.25 和 7.75 只相距 0.5。周期矩形允许下界大于上界，表示跨越接缝。参见[周期查询示例](README.md#periodic-boundaries)。

## 命令行和示例

点集 CSV 首行是表头。`--label` 指定标签，`--cols` 指定坐标列及其顺序。默认使用标签以外的所有列。批量查询文件没有表头，每行放一个查询点。解析器支持表头 BOM、引号内逗号和双引号转义，带引号的字段须在同一行闭合。拼错选项或缺少参数值时程序会报错。

```bash
moon run cmd/main -- --points examples/cities.csv --label city --query 121.5,37.5 --k 3 --metric l1
moon run cmd/main -- --points examples/cities.csv --label city --queries examples/city_queries.csv --k 2 --metric l1
moon run examples/count_neighbors
moon run examples/knn_classify
moon run examples/dbscan
```

`--query`、`--queries`、`--box` 和 `--pairs` 四选一。点查询可以指定 `--k` 或 `--radius`，`--json` 用于程序读取。最后三个例子分别演示站点与服务点的配对计数、双月形数据分类和密度聚类。

## 实现和验证

建树时沿包围盒最长边按中点划分，必要时移动切分面。遍历用显式栈，最近邻搜索优先访问较近的子树，并用到包围盒的下界剪枝。`knn_with_stats` 可查看访问节点和计算距离的次数。`KdError` 区分维度不符、非有限坐标和无效参数。详见[接口列表](pkg.generated.mbti)。

完整测试共 994 项，CI 在 wasm-gc、js、wasm、native 四个后端上各跑一遍。Windows 和 ARM 架构的 Linux（含 native）上也会跑评审脚本和测试。常规测试直接使用仓库内的参照数据，无须安装 Python。在源码根目录运行以下检查。

```bash
moon fmt --check
moon check --deny-warn
moon build
moon test --target wasm-gc
moon test --target js
moon test --target wasm
```

对照 SciPy 1.15.3 的 cKDTree，并用穷举搜索验证查询结果。随机差分测试含 288 组点集，NumPy 种子为 20261272，覆盖多种维度、叶大小、重复点及查询边界。参见[随机样本](testdata/golden/random_differential.json)和[完整验证方法](README.md#how-it-is-verified)。

## 性能

在 20,000 个二维均匀随机点中查找 5 个最近邻，每次暴力搜索要计算 20,000 个距离。[早期样本](https://github.com/Quietcatalpa/kdtree/blob/0c61b79370d1e9542cfa8b4c2f0f28358eb856c7/README.md)使用种子 11，200 次查询平均计算 27.27 个距离，约为 27 次。当前示例使用 ChaCha8 和种子 `kdtree-query-work-stats-20261211`，欧氏距离、叶容量 16，200 次查询平均计算 29.81 个距离。换一组点或查询位置，访问的节点和计算次数都会变化。

在仓库根目录运行 `moon run examples/work_stats` 可复核下表。计数表示算法执行的操作量，耗时另见下方的计时测试。

| 维度 | 平均距离计算次数 | 平均访问节点数 |
|---:|---:|---:|
| 2 | 29.81 | 16.995 |
| 3 | 56.375 | 25.63 |
| 5 | 172.855 | 65.245 |
| 8 | 766.135 | 239.345 |

准备[指定 Python 依赖](tools/requirements.txt)，运行 `python tools/compare.py`。[实测数据](tools/compare/results.csv)来自作者的 Windows 笔记本，使用 Moon 0.1.20261207、Node 24.15.0、NumPy 2.2.6 和 SciPy 1.15.3。MoonBit 使用 release 构建。两端用同一随机序列，叶大小为 16，SciPy 关闭 `balanced_tree` 和 `compact_nodes`。

单位为毫秒。Build 是一次建树的耗时，其余列为 64 个查询点一整批的耗时。Radius 和 Count 使用半径 0.05，前者返回排序后的索引，后者与预先建好的查询树做双树计数。预热一轮后取三轮中位数，每轮 k 近邻和半径查询各取十批平均值。排除输入生成、编译和启动。脚本核对 k=5 的索引和、点对总数，并在 MoonBit 内对照半径命中数。

| n | d | Runtime | Build | k=1 | k=5 | Radius | Count |
|---:|---:|:---|---:|---:|---:|---:|---:|
| 10000 | 2 | SciPy | 1.1818 | 0.0948 | 0.1064 | 0.5424 | 0.9132 |
| 10000 | 2 | wasm-gc | 1.2866 | 0.1091 | 0.3415 | 0.5871 | 8.0682 |
| 10000 | 2 | JS | 2.3988 | 0.1072 | 0.1690 | 0.7429 | 4.6930 |
| 10000 | 3 | SciPy | 1.1438 | 0.1040 | 0.1374 | 0.1586 | 1.0154 |
| 10000 | 3 | wasm-gc | 1.6114 | 0.1902 | 0.3420 | 0.3628 | 4.8084 |
| 10000 | 3 | JS | 3.6500 | 0.1351 | 0.2363 | 0.2228 | 7.1760 |
| 10000 | 5 | SciPy | 1.1455 | 0.1767 | 0.2747 | 0.1109 | 1.8884 |
| 10000 | 5 | wasm-gc | 1.9058 | 0.6613 | 0.7789 | 0.2030 | 7.7650 |
| 10000 | 5 | JS | 3.6830 | 0.3497 | 0.7294 | 0.1487 | 15.9658 |
| 10000 | 8 | SciPy | 1.1657 | 0.5333 | 0.9569 | 0.1281 | 3.1729 |
| 10000 | 8 | wasm-gc | 2.6942 | 1.8981 | 3.7620 | 0.2303 | 11.7645 |
| 10000 | 8 | JS | 5.7343 | 1.5475 | 2.8273 | 0.2622 | 24.7814 |
| 100000 | 2 | SciPy | 13.9867 | 0.1156 | 0.1205 | 3.4719 | 7.5693 |
| 100000 | 2 | wasm-gc | 15.7906 | 0.1061 | 0.1419 | 3.9477 | 27.4153 |
| 100000 | 2 | JS | 32.3231 | 0.1630 | 0.1876 | 4.9540 | 46.7340 |
| 100000 | 3 | SciPy | 18.0962 | 0.1291 | 0.1771 | 0.5181 | 8.0006 |
| 100000 | 3 | wasm-gc | 23.8253 | 0.2036 | 0.2888 | 0.9234 | 32.9766 |
| 100000 | 3 | JS | 38.9897 | 0.1953 | 0.3303 | 0.8777 | 63.1766 |
| 100000 | 5 | SciPy | 17.6736 | 0.2650 | 0.4323 | 0.3789 | 23.7046 |
| 100000 | 5 | wasm-gc | 24.7635 | 0.6207 | 1.2846 | 0.3582 | 62.2599 |
| 100000 | 5 | JS | 56.3149 | 0.6079 | 1.2310 | 0.3450 | 127.3641 |
| 100000 | 8 | SciPy | 16.0820 | 1.0957 | 2.0034 | 0.1725 | 26.8942 |
| 100000 | 8 | wasm-gc | 36.4594 | 4.0409 | 8.6564 | 0.4317 | 113.5196 |
| 100000 | 8 | JS | 70.8003 | 3.7070 | 7.0619 | 0.3850 | 230.9091 |

本次测量中，SciPy 在建树和双树计数上更快。10 万个二维点时，wasm-gc 的单近邻查询接近 SciPy。到八维时差距扩大，选择索引结构前应使用自己的维度和查询分布复测。

## 限制与参考

建树后不能增删点。极度不均匀的分布可能令建树时间达到平方量级。等距点的顺序和第 k 名选择可能与 SciPy 不同，浮点舍入也可能改变恰好落在边界上的点。暂不支持近似搜索、其他距离度量或 GPU 加速。

mooncakes 上的几个空间索引解决的是不同问题。`yiwnagmolu/moonhnsw` 面向高维向量，返回近似结果。`LING71671/moon_strtree`、`tc-adventureking/rbush` 和 `ZYK-ai-nb/moon-geo` 是 R 树，按矩形或几何体的重叠关系检索。`varalla/supercluster` 按缩放级别聚合地图标记，内部使用二维 k-d 树。kdtree 索引任意维的点，精确返回最近邻、半径内的点和点对计数，支持三种距离和周期边界，每种查询都与 SciPy `cKDTree` 对照。

采用 [MIT 许可证](LICENSE)。滑动中点策略参考 Maneewongvatana 与 Mount（1999）。详见[资料来源](README.md#references)和[开发说明](README.md#development-notes)。

## 第三方项目与许可证

本项目独立实现，没有复制下列项目的源代码。

| 项目 | 许可证 | 用途 |
|---|---|---|
| [SciPy 1.15.3 `cKDTree`](https://github.com/scipy/scipy/tree/v1.15.3/scipy/spatial/ckdtree) | [BSD-3-Clause](https://github.com/scipy/scipy/blob/v1.15.3/LICENSE.txt) | 对照测试的参照结果。双树点对计数采用其文档介绍的包围盒剪枝思路，浮点比较参考其 `distance.h` |
| [NumPy 2.2.6](https://github.com/numpy/numpy/tree/v2.2.6) | [BSD-3-Clause](https://github.com/numpy/numpy/blob/v2.2.6/LICENSE.txt) | 用固定种子生成测试点和查询点 |
| [MoonBit core](https://github.com/moonbitlang/core) | [Apache-2.0](https://github.com/moonbitlang/core/blob/main/LICENSE) | 运行时依赖。欧氏距离按 2 的幂缩放的做法参考其 [`math.hypot`](https://github.com/moonbitlang/core/tree/main/math)，该做法源自 [musl](https://musl.libc.org/)（MIT） |
| [`moonbitlang/x` 0.5.10](https://mooncakes.io/docs/moonbitlang/x) | [Apache-2.0](https://mooncakes.io/docs/moonbitlang/x) | 运行时依赖，读取文件 |
