# usagecost

大模型调用用量成本核算：接收 token 用量记录，按外置价格表算出每笔花费，按项目 / 模型归集，给出预算三态判定（正常 / 预警 / 超支）；还能在调用前按 `max_tokens` 上限做最坏估算，超出预算就拦停（`--check`）；`--json` 为脚本与看板提供单行机器可读输出。

已发布到 mooncakes.io：<https://mooncakes.io/docs/3443476766/usagecost>（`3443476766/usagecost`）。最新公开版 **`0.1.6`** 新增零依赖浏览器演示（<https://3443476766.github.io/usagecost/>，MoonBit 编译为 wasm-gc 在本地计算，页面用一句大白话说明余额、超支、预警或调用放行结论）、可复用的 `cmd/web` 桥接、4 个确定性性质测试，并把 CLI 拆成参数/报表/渲染/入口四个文件；`0.1.5` 新增 `--json`：普通报表、`--check` 与错误均输出单行 JSON，同时给整数微元与 6 位小数金额字符串，退出码语义不变；`0.1.4` 加固重复报价、标签控制字符/双向控制符、终端清理、累计金额溢出、`--check --csv` 互斥与越界 `--warn`；`0.1.3` 新增 `--check`；`0.1.2` 将金额与计价改为 Int64 并给 CSV 加转义与防公式注入。`moon add 3443476766/usagecost` 会取到最新发布版。

许可证：**Apache License 2.0**（仓库根目录 [`LICENSE`](LICENSE)，`moon.mod` 中 `license = "Apache-2.0"`）。

全程离线，不发起网络请求、不调用任何模型 API、不需要 API Key。默认编译到 wasm 目标，因此不需要宿主机有 C 编译器；只有改走 native 后端时才要求 `cc` / `gcc` / `clang`。

> 本文件是 MoonBit / mooncakes 约定格式的说明；面向普通用户的完整版（安装、排错、项目结构）见 [`README.md`](README.md)。

## 快速开始

**先拿到代码。不用装 git**，用 ZIP 就行：

```bash
# 方式 A：ZIP 压缩包（无需 git）
curl -L -o usagecost.zip https://codeload.github.com/3443476766/usagecost/zip/refs/heads/main
unzip usagecost.zip
cd usagecost-main          # ZIP 解压出来的目录名

# 方式 B：已装 git 的话
git clone https://github.com/3443476766/usagecost.git
cd usagecost               # git clone 出来的目录名
```

也可以在浏览器打开 <https://github.com/3443476766/usagecost>，点 `Code` → `Download ZIP`。Windows PowerShell 用 `curl.exe` 下载、`Expand-Archive usagecost.zip -DestinationPath .` 解压。

**在别的 MoonBit 项目里当库引用**（不下载仓库，也不需要命令行入口）：

```bash
moon add 3443476766/usagecost
```

并在使用它的包里的 `moon.pkg` 写 `import { "3443476766/usagecost" }`；之后直接调用 `@usagecost.parse_usage_line` / `parse_price_line` / `cost_micro` / `group_sum` / `verdict_with_warn` / `fmt_micro` 等公开函数。模块页面：<https://mooncakes.io/docs/3443476766/usagecost>。

> ⚠️ 两种方式**目录名不一样**（`usagecost-main` 与 `usagecost`），`cd` 错了就会提示找不到 `moon.mod`。进去后 `ls` / `dir` 能看到 `moon.mod` 和 `cmd/` 才算对。

然后在项目根目录：

```bash
# 1. 跑测试（离线，无需任何配置，92 个测试）
moon test

# 2. 跑一份报表（豆包 lite 单价：0.80 / 2.70 元每百万 token）
moon run cmd/main -- \
  "2026-12-05,合同模板,doubao-seed-2.1-lite,1200,800;2026-12-05,客户回访,doubao-seed-2.1-lite,1500,600" \
  "doubao-seed-2.1-lite,800,2700" \
  10000
```

输出：

```
usagecost 报表
记录数: 2
总花费: 0.005940 元 (5940 微元)

按项目
  合同模板  0.003120 元
  客户回访  0.002820 元

按模型
  doubao-seed-2.1-lite  0.005940 元

预算: 0.010000 元 -> 正常
```

## 一键运行（验收推荐）

不想记长命令的话，在仓库根目录直接执行：

| 系统 | 命令 |
|---|---|
| Windows | 双击 `run_demo.bat`；或在 cmd 里执行 `run_demo.bat`，PowerShell 里执行 `.\run_demo.bat`（PowerShell 必须带 `.\` 前缀） |
| Linux / macOS / Git Bash | `./run_demo.sh` |

八个场景（单项目 / 预算正常 / 预警 / 超支 / CSV / 宽容输入 / `--check` 调用前放行与拦停 / `--json` 机器可读输出）加一轮测试，一次跑完。已验证工具链为 `moon 0.1.20261218 (6ec65ea)` + `moonc v1.0.0-rc3+59b6157b9 (2026-12-22)`，满足验收要求的 `moonc >= v1.0.0-rc3`。

> **Windows 用户请注意**：这两个脚本开头都已执行 `chcp 65001`。如果你要自己手敲命令，请先切换控制台代码页，否则 Windows 会按 GBK 解码 UTF-8 输出 —— 结果是中文变乱码，而且字节错位会把换行符吃掉，多行报表会挤成一行。
>
> - cmd：`chcp 65001`
> - PowerShell：`[Console]::OutputEncoding = [System.Text.Encoding]::UTF8`
> - 或者干脆用 Git Bash，没这个问题。

## 用法

```
moon run cmd/main -- <用量记录> <单价表> [预算微元] [--warn 百分比] [--csv | --json] [--no-color] [--check] [--version]
```

| 参数 | 说明 |
|---|---|
| 用量记录 | `date,project,model,input_tokens,output_tokens`，多条用 `;` 分隔 |
| 单价表 | `model,input_micro_per_ktoken,output_micro_per_ktoken`，多条用 `;` 分隔 |
| 预算微元 | 可选。1 元 = 1,000,000 微元，例如 `1000` 表示 0.001 元 |
| `--warn 百分比` | 可选。达到预算的百分之几开始预警，例如 `--warn 80`；只接受 `0`–`100` 的整数，越界报错（退出码 3） |
| `--csv` | 可选。在报表末尾追加 `key,amount_micro,amount_yuan` 便于二次处理 |
| `--json` | 可选。只输出单行 JSON + 换行（报表、`--check`、错误均有固定结构）；可与 `--check` / `--warn` 组合，不能与 `--csv` 同用；退出码不变 |
| `--no-color` | 可选。关闭预警横幅的终端颜色（重定向到文件时建议加上） |
| `--version` | 可选。打印版本号与仓库地址后退出 |
| `--check` | 可选。调用前预算检查：把每条记录当上限估算，0 放行 / 2 拦停 / 3 输入有误；需要同时给预算，且不能与 `--csv` 同用 |

单价单位是「微元 / 千 token」，数值等于「**元 / 百万 token × 1000**」。示例里的 `800 / 2700` 就是豆包 `doubao-seed-2.1-lite` 的官方价 0.80 元 / 2.70 元。注意币种：部分厂商标价是美元，填进去算出来的就是美元。

> `--warn` / `--csv` / `--json` / `--no-color` / `--check` 必须写在 `--` 之后；写在前面时，选项会连同后面那个 `--` 一起原样传给程序，程序报 `错误: 未知选项: --`（退出码 3）。

### JSON 输出（`--json`）

`--json` 输出恰好一行 JSON 加换行，不带报表标题、颜色横幅或 CSV。`*_micro` 是 Int64 整数微元，`*_yuan` 是固定 6 位小数的字符串，不引入浮点误差。退出码与文本模式相同：`0` 正常/放行，`1` 预警，`2` 超支/拦停，`3` 输入有误。

```bash
moon run cmd/main -- --json \
  "2026-12-05,合同模板,doubao-seed-2.1-lite,1200,800;2026-12-05,客户回访,doubao-seed-2.1-lite,1500,600" \
  "doubao-seed-2.1-lite,800,2700" 10000 --warn 80
```

```json
{"schema_version":1,"mode":"report","records":2,"total_micro":5940,"total_yuan":"0.005940","by_project":[{"key":"合同模板","amount_micro":3120,"amount_yuan":"0.003120"},{"key":"客户回访","amount_micro":2820,"amount_yuan":"0.002820"}],"by_model":[{"key":"doubao-seed-2.1-lite","amount_micro":5940,"amount_yuan":"0.005940"}],"budget":{"limit_micro":10000,"limit_yuan":"0.010000","verdict":"normal","warn_percent":80,"used_percent":"59.4%"}}
```

- 报表字段：`schema_version=1`、`mode="report"`、`records`、`total_micro` / `total_yuan`、`by_project`、`by_model`、`budget`。分组数组保持 key 首次出现顺序，元素为 `{key, amount_micro, amount_yuan}`；无预算时 `budget` 为 `null`，有预算时为 `{limit_micro, limit_yuan, verdict, warn_percent, used_percent}`，`verdict` 为 `normal` / `warn` / `over`，预算为 0 时 `used_percent` 为 `null`。
- `--check` 字段：`mode="check"`、`records`、`worst_micro` / `worst_yuan`、`limit_micro` / `limit_yuan`、`decision`（`allow` / `block`）、`delta_micro` / `delta_yuan`（`limit - worst`，超支为负）、`warn_percent`、`warning`（超支时为 `false`，预警仍放行）。例：预算 `1000`、最坏 `450`、`--warn 50` 时 `decision="allow"`、`delta_micro=550`、`warning=false`。
- 错误字段：非法输入、未知选项、互斥组合等输出 `{"schema_version":1,"error":"..."}`，退出码 `3`；字符串转义引号、反斜杠及控制字符，危险字符先按终端清理规则替换。
- `--json` 与 `--csv` 任意顺序同时出现均报错；显式 `--json` 但缺位置参数也输出错误 JSON 并返回 `3`（完全无参数仍打印用法返回 `0`）；`--version` 保持文本输出。脚本可用 `json.loads(stdout)` 解析，但请以退出码决定控制流；错误只有字符串字段，不带数值错误码；输出不含时间戳或请求 ID。

### 调用前拦停（`--check`）

调用前拿不到真实的输出 token 数，唯一能确定的上限是接口参数 `max_tokens`。`--check` 的约定：

- **已发生的调用**照常写成记录，填真实 `input_tokens` / `output_tokens`；在 `--check` 里也统一用 `cost_micro_upper` 向上取整估算（更保守）；
- **本次待发起的调用**再追加一条：`input_tokens` 填用对应模型分词器事先数出来的输入 token 数（含 system、工具定义、历史消息），`output_tokens` 填这次请求的 `max_tokens` 上限；
- 工具按 `cost_micro_upper` 对每条记录估算（输入、输出各自向上取整，只多算不少算），合计为最坏花费；
- 最坏花费 **大于** 预算 → 打印「拦停」，退出码 `2`；**小于等于**预算 → 打印「放行」，退出码 `0`；缺预算或输入有误 → `3`。`--warn` 在 `--check` 下只对预警线多打一行提示，仍放行（退出码 `0`）。

```bash
# 已花 3120 微元 + 本次输入 2000 token、max_tokens 800 -> 最坏共 6880 微元 <= 10000，放行
moon run cmd/main -- --check \
  "2026-12-05,合同模板,doubao-seed-2.1-lite,1200,800;2026-12-06,合同模板,doubao-seed-2.1-lite,2000,800" \
  "doubao-seed-2.1-lite,800,2700" 10000
```

```
usagecost 调用前预算检查
记录数: 2
最坏花费: 0.006880 元 (6880 微元)
预算: 0.010000 元
结论: 放行，距预算还剩 0.003120 元
```

把末位 `max_tokens` 改成 2000，最坏 10120 微元超出预算，退出码 `2`：

```bash
if moon run cmd/main -- --check "$SPENT_AND_PLANNED" "$PRICE" "$BUDGET" >/dev/null; then
  call_model                   # 只有放行（退出码 0）才发起调用
  append_actual_usage_to_log   # 调用后拿接口返回的 usage 记账
else
  echo "最坏情况会超预算，已拦停，不发起调用" >&2
fi
```

工具本身不调用模型、不联网、不自带分词器：`input_tokens` 要用对应模型的分词器或厂商计数接口事先拿到，`max_tokens` 是请求里设置的上限。这是保守上限（宁可多估提前停，不会少估放行），真实花费以调用后接口返回的 `usage` 为准。`--check` 不支持 `--csv`。

### 预算三态

不给 `--warn` 时只有「正常 / 超支」两种结论；给了 `--warn` 就变成三态，判定优先级是 **超支 > 预警 > 正常**：

```
预算: 0.010000 元 -> 正常 (已用 59.4%，预警线 80%)
预算: 0.010000 元 -> 预警 (已用 59.4%，预警线 50%)
预算: 0.005000 元 -> 超支 (已用 118.8%，预警线 80%)
```

已用比例保留一位小数并**向下截断**，不会把没花到的钱说成花到了。

### 预警横幅

预警或超支时，报表末尾会多一块醒目的横幅（黄色 = 预警，红色 = 超支）：

```
============================================================
  [预警] 已用 59.4%，预警线 50%，距预算还剩 0.004060 元
============================================================
```

横幅只用等号边框、不含右侧竖线，因此中文宽度不会影响对齐。重定向到文件或终端不支持颜色时，加 `--no-color` 去掉转义码。

### 退出码

方便接 CI 或脚本卡点：

| 退出码 | 含义 |
|---|---|
| 0 | 正常（`--check` 下为放行） |
| 1 | 预警（仅事后报表；`--check` 下预警只提示、仍返回 0） |
| 2 | 超支（`--check` 下为拦停） |
| 3 | 输入有误（含参数缺失/非法、重复报价、累计越界） |

不给任何参数只打印用法并返回 `0`；带参数但位置参数不足两个（或 `--check` 缺用量/单价/预算）返回 `3`；`--version` 返回 `0`。日期、项目名、模型名必须非空且不含控制字符/双向文本控制符/行分隔符/BOM，错误文本与报表中的危险字符会替换为 `?`；同一模型重复报价会报错，不再静默取第一条。

```bash
moon run cmd/main -- "$U" "$P" 10000 --warn 50 || echo "预算已经吃紧，构建不通过"
```

### 输入宽容度

手工粘贴长参数容易带出输入法状态，以下都能正常解析，不用逐字重敲：

- 全角逗号 `，` 和全角分号 `；`
- 字段两侧的空格、制表符
- 用换行代替 `;` 分隔多条记录
- 末尾多余的 `;` 或 `；`

```bash
# 这一行里同时有全角逗号、多余空格、末尾多余分号
moon run cmd/main -- "2026-12-05， 合同模板 , doubao-seed-2.1-lite , 1200 , 800 ；" "doubao-seed-2.1-lite，800，2700" 10000
```

更多可直接复制的场景见 [`examples/README.md`](examples/README.md)。

## 已实现

- 用量记录与价格表的解析（字段数不符时报错，不静默兜底）
- 宽容解析：全角逗号/分号、字段空格、换行分隔、末尾多余分隔符
- 单笔计价（整数微元，全程无浮点）
- 调用前上限估算 `cost_micro_upper`（输入、输出各自向上取整）与 `--check` 预算检查（放行 / 拦停 / 缺预算报错）
- 按 key 归集求和（保持首次出现顺序）
- 预算三态判定（正常 / 预警 / 超支，等于预算不算超支，达到预警线即预警）
- 预警横幅（等号边框 + 终端颜色，可 `--no-color` 关闭）
- 退出码（0 正常或放行 / 1 预警 / 2 超支或拦停 / 3 输入有误）
- 金额格式化（固定六位小数）与已用比例格式化（一位小数，向下截断）
- CSV 渲染与命令行输出（key 列按 RFC 4180 转义，首个非空白字符为 `= + - @` 或开头为制表符/换行的字段补单引号防公式注入）
- `--json` 单行机器可读输出（普通报表、`--check`、错误三种结构；金额同时提供整数微元与 6 位定点小数字符串；与 `--csv` 互斥）
- 命令行入口：参数传入，报表输出，异常转可读文本不崩溃

## 设计取舍

**为什么用整数微元存金额。** 浮点数累加会产生 `0.1 + 0.2 != 0.3` 这类误差，账目对不上时无法判断是算法错还是精度错。统一用整数微元后，任何一次汇总结果都可逐位复核。

**为什么核心函数不碰 IO。** `(用量, 价格) -> 金额` 这类函数不读时间、不读文件、不发请求，给定输入必然得到同一输出，因此可以脱离运行环境断言，测试也不需要 mock 网络。

**为什么数据从参数传入而不是读文件。** MoonBit 的文件读写只在 native 后端可用，而 native 编译需要系统 C 编译器。为了让「克隆下来一条命令就能跑出结果」在任何机器上都成立，命令行只依赖命令行参数这一层，不依赖文件系统。日志里的原始记录可以用任意工具提前抽成这几行参数。

**为什么价格表外置。** 模型调价频繁，价格写死在代码里意味着每次调价都要重新编译和发版。放到外部文本后，改一行即可。

## 如何验证

三条命令，全程不需要联网、不需要钥匙、不需要额外安装：

```bash
moon test                                                        # 92 个测试全绿
moon run cmd/main                                               # 打印用法
moon run cmd/main -- "2026-12-01,a,m,1000,500" "m,150,600" 1000  # 打印报表
```

相同输入多次运行，输出逐字一致 —— 报表内容本身也是断言对象（`cmd/main/main_wbtest.mbt`）。

## 已知局限

- 不自带分词器：普通报表只读记录里已有的 token；`--check` 的输入 token 数也要调用方用对应模型的分词器或厂商计数接口事先算好。`--check` 是在未发起调用时按 `input_tokens` + `max_tokens` 做最坏估算，不代表实际花费，调用后真实输出以接口返回的 `usage` 为准。
- `--check` 是保守上限不是精确预测：逐条向上取整、依赖调用方填写的 `max_tokens` 与输入计数正确；不处理分档计价、缓存命中或阶梯折扣（仍需先折算单价）；`--check` 不支持 `--csv`。
- 不做汇率换算，价格表须与账单币种一致
- 不自动更新价格表，需人工维护
- 参数长度受命令行长度限制，超大批量建议后续版本支持按文件路径读取
- 不做多用户 / 多租户隔离
- **数值有明确上限，超过就报错而不是溢出。** token 数、单价、预算都要求非负整数；单条 token 数上限 1,000,000,000、单价上限 1,000,000 微元/千 token，超出直接报错（退出码 3）。金额与中间乘积全程 Int64（795,365 输出 token @2700 正确算出 2,147,485 微元），已用比例也在 Int64 内计算（2,268,000 微元 / 1 微元显示 `226800000.0%`）；`0.1.4` 起累计金额上限 9,223,372,036,854,775 微元（约 92.23 亿元），触顶报错而不回绕。人工填写的价格与用量是否真实、完整，程序无法校验。
- **逐条向下取整，小额记录会被算成 0。** 计算式是 `token × 单价 ÷ 1000` 的整数除法，输入与输出**各自整除一次、各自向下取整**，所以每条记录最多比精确值少近 2 微元（不是 1 微元）。**没有「最少算 1 微元」的保底**：例如输入、输出各 1 token，单价 999 微元/千 token，精确值 0.999 + 0.999 = 1.998 微元，工具记为 0 微元。这是刻意的：宁可少算也不虚报，总量上误差可忽略。
- **CSV 只做字段转义，不是完整表格生成器。** `--csv` 只按项目聚合出三列，文本列按 RFC 4180 转义并防前导空白/控制符公式注入，不含按模型与总计，需要时请换项目名再跑一次；`--check` 与 `--csv` 互斥。
- **浏览器演示是本地单页工具。** 不保存历史、不上传数据，刷新恢复示例；支持核算、归集、预算三态与 `--check`，顶部会给出余额、超支、预警或放行/拦停的大白话结论，不暴露 `--csv` 等命令行专属选项。
- **JSON 是单文档输出，不是完整可观测性平台。** `--json` 固定输出一个 JSON 对象（`schema_version: 1`）并以换行结束，不分页、不流式、不读文件；错误只有 `error` 字符串而无机器错误码，控制流仍以退出码为准。`by_project` / `by_model` 保持首次出现顺序而非金额排序；`--version` 仍是文本；`--json` 与 `--csv` 互斥。输出不含调用时间戳、请求 ID 等日志字段。

## 许可

**Apache-2.0**，全文见 [LICENSE](LICENSE)，版权人「3443476766」，年份 2026。

每个手写源码文件开头都带 `SPDX-License-Identifier: Apache-2.0` 标识，`moon.mod` 里也写了 `license = "Apache-2.0"`，机器可读。

商用、修改、再分发均可，保留版权声明与许可证副本即可；软件按现状提供，不附带担保。
