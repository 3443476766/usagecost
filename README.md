# usagecost

[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)
[![check](https://github.com/3443476766/usagecost/actions/workflows/stable_check.yml/badge.svg)](https://github.com/3443476766/usagecost/actions/workflows/stable_check.yml)
[![pages](https://github.com/3443476766/usagecost/actions/workflows/pages.yml/badge.svg)](https://3443476766.github.io/usagecost/)

给大模型调用记账的小工具：把 token 用量记录按外置价格表算成钱，按项目 / 模型归集，给出预算三态判定（正常 / 预警 / 超支）；还能在调用前按 `max_tokens` 上限做最坏估算，超出预算就拦停（`--check`）。需要接入脚本或看板时，加 `--json` 获取稳定的单行机器可读输出。

**开源许可证：Apache License 2.0**，全文见仓库根目录 [`LICENSE`](LICENSE)；源码文件头也带 `SPDX-License-Identifier: Apache-2.0`。

**在线试用浏览器演示**：<https://3443476766.github.io/usagecost/> —— 不用安装工具链，打开即可输入用量与单价，实时看到成本、预算预警和调用前判定，并用一句大白话告诉你还剩多少、有没有超支、这次调用能不能发。计算由仓库里的 MoonBit 编译为 wasm-gc，在你的浏览器本地完成，不上传数据、不依赖 CDN。

**已发布到 mooncakes.io**：<https://mooncakes.io/docs/3443476766/usagecost>（模块名 `3443476766/usagecost`）。最新公开版 **`0.1.6`** 新增零依赖浏览器演示、可复用的 `cmd/web` WASM 桥接、4 个确定性性质测试，并把 CLI 按参数 / 报表 / 渲染 / 入口拆分；`0.1.5` 新增 `--json`：普通报表、`--check` 与错误均可输出单行 JSON，金额同时给整数微元与定点小数字符串，退出码语义不变；`0.1.4` 加固了重复报价、标签控制字符/双向控制符、终端清理、累计金额溢出、`--check --csv` 互斥与越界 `--warn`；`0.1.3` 新增 `--check` 调用前预算检查；`0.1.2` 把金额与计价统一为 Int64，修复 795,365 输出 token 的 Int32 溢出，并给 CSV 加了 RFC 4180 转义和公式注入防护；`0.1.1` 修复了「已用比例」在极端预算下的溢出。`moon add 3443476766/usagecost` 会取到最新发布版。

**它不联网、不要 API Key、不调用任何模型接口。** 默认编译到 wasm 目标，所以**不需要 C 编译器**；只有改走 native 后端时才要求宿主机有 `cc` / `gcc` / `clang`。

```
moon run cmd/main -- "2026-12-05,合同模板,doubao-seed-2.1-lite,1200,800" "doubao-seed-2.1-lite,800,2700"
```

（还没把代码拿到本地？先看下面第一节「跑起来」，**不用装 git**，浏览器下载 ZIP 就行。）

---

## 一、跑起来（四步）

### 第 1 步：确认 MoonBit 工具链可用

```bash
moon version --all    # 同时打印 moon / moonc / moonrun 版本
```

`moonc` 版本要求 **v1.0.0-rc3 或更高**（验收门槛）。能打印出版本号就跳过本节。如果提示 `moon: command not found` / `'moon' 不是内部或外部命令`，说明 MoonBit 没装或没进 PATH：

- 安装地址：<https://www.moonbitlang.com/download/>
- 装完**重新开一个终端**，再执行 `moon version --all`

> 本项目在 `moon 0.1.20261218 (6ec65ea)` + `moonc v1.0.0-rc3+59b6157b9 (2026-12-22)` 上完成检查、构建、测试、格式化与覆盖率验证，满足 `moonc >= v1.0.0-rc3`。语言版本与编译目标由 `moon.mod` 声明（`preferred_target = "wasm"`）；本库不引入任何第三方依赖，`moon` 不会下载任何包。若你的 `moonc` 更旧，请先升级工具链；CI 也会重新生成并校验 `*.generated.mbti`，避免 rc3 的头注释差异导致格式检查失败。

### 第 2 步：拿到代码

**不需要装 git**，用浏览器下载 ZIP 压缩包就行。二选一：

**① 用浏览器下载（最省事，不用记命令）**

打开仓库主页 <https://github.com/3443476766/usagecost>，点右上角绿色的 **`Code`** 按钮 → **`Download ZIP`**，保存成 `usagecost-main.zip`，解压即可。

**② 用命令行下载 ZIP**

直链是 `https://codeload.github.com/3443476766/usagecost/zip/refs/heads/main`。

Windows PowerShell（`curl.exe` 是系统自带的，不用装）：

```powershell
curl.exe -L -o usagecost.zip https://codeload.github.com/3443476766/usagecost/zip/refs/heads/main
Expand-Archive usagecost.zip -DestinationPath .
```

Linux / macOS / Git Bash：

```bash
curl -L -o usagecost.zip https://codeload.github.com/3443476766/usagecost/zip/refs/heads/main
unzip usagecost.zip
```

**③ 已经装了 git 的话**

```bash
git clone https://github.com/3443476766/usagecost.git
```

**④ 只在别的 MoonBit 项目里引用核心库（不跑命令行）**

```bash
moon add 3443476766/usagecost
```

不用下载整个仓库，直接把 `@usagecost` 的解析、计价、归集、预算判定作为依赖引入；最小示例见第七节末尾。

> 国内网络拉不动 GitHub 时，可以套第三方加速前缀，ZIP 和 clone 都行：
> - ZIP：`https://gh-proxy.com/https://github.com/3443476766/usagecost/archive/refs/heads/main.zip`
> - clone：`https://gh-proxy.com/https://github.com/3443476766/usagecost.git`
>
> 这是**社区第三方服务，我们不作担保**，也不掌握它的可用性。介意的话就用 ①② 的原生地址直连。

> ⚠️ **解压出来的目录名要看清楚**：ZIP 方式解压得到的是 `usagecost-main`，`git clone` 得到的是 `usagecost`。下一步 `cd` 的目录名不一样，这是设错路径最常见的原因。

### 第 3 步：进入项目根目录

```bash
cd usagecost-main     # ZIP 方式解压出来的目录名
# cd usagecost        # 如果是用 git clone 拿的，目录名是这个
```

进去后先自检一下，确认文件在不在：

```bash
ls          # Linux / macOS / Git Bash
dir         # Windows cmd / PowerShell
```

能同时看到 `moon.mod`、`LICENSE`、`cmd/` 三样，就说明找对地方了。

> ⚠️ 必须在这个根目录执行命令。进到 `cmd/main/` 里面再跑 `moon run cmd/main` 会报 `failed to resolve path`。

### 第 4 步：跑一条命令

三种方式任选其一。

**方式 A：一键脚本（最省事，推荐验收时用）**

| 系统 | 怎么做 |
|---|---|
| Windows | 双击 `run_demo.bat`；或在 cmd 里执行 `run_demo.bat`，PowerShell 里执行 `.\run_demo.bat`（PowerShell 必须带 `.\` 前缀） |
| Linux / macOS / Git Bash | `./run_demo.sh` |

脚本会自动切到 UTF-8 代码页（`chcp 65001`），然后把 8 个场景（含 `--check` 调用前放行与拦停、`--json` 机器可读输出）+ 一轮测试全部跑完，不需要记长命令。

> Windows 脚本里的项目名用 `contract` / `feedback` 而不是「合同模板」/「客户回访」：`cmd.exe` 按系统代码页解析批处理文件，UTF-8 中文写在 `.bat` 里会直接破坏语法（报「此时不应有 …」）。报表正文仍是中文，因为那是 `moon` 打印的。中文项目名的等价命令见 `run_demo.sh` 和下面的示例。

**方式 B：手敲一条完整命令**

```bash
moon run cmd/main -- "2026-12-05,合同模板,doubao-seed-2.1-lite,1200,800;2026-12-05,客户回访,doubao-seed-2.1-lite,1500,600" "doubao-seed-2.1-lite,800,2700" 10000 --warn 80
```

**方式 C：先跑测试，确认环境没问题**

```bash
moon test
```

看到 `Total tests: 92, passed: 92, failed: 0.` 就说明代码和环境都正常。

**方式 D：浏览器演示（WASM，本地计算）**

在线版直接打开 <https://3443476766.github.io/usagecost/>。想在本地运行，在仓库根目录执行：

```bash
bash scripts/build-web.sh                 # moon build --target wasm-gc --release，并复制产物到 web/usagecost.wasm
python -m http.server -d web 8000         # 打开 http://127.0.0.1:8000/
```

页面是零依赖静态文件（`web/index.html`、`styles.css`、`app.js` + 构建出的 `usagecost.wasm`），所有输入只在当前页面内存中处理。第一次打开可以先看右侧「三步看结果」，点预算充足、触发预警、已经超支、调用前·可放行、调用前·会拦停五组示例；数字格式有折叠说明，开启「调用前检查」后会明确标成最坏情况预测。结果顶部用一句大白话直接回答还剩多少钱、超支多少、最坏花费占预算多少、这次调用能不能发，下面再列按项目/模型汇总和与 CLI 同口径的 JSON；任意改动输入都会自动重算。`web/usagecost.wasm` 是构建产物、不提交到 main；线上由 GitHub Pages 工作流每次从源码重建并发布到 `gh-pages` 分支。

---

## 二、看懂输出

上面方式 B 的真实输出（这里加了 `--no-color`，所以没有颜色转义码）：

```
usagecost 报表
记录数: 2
总花费: 0.005940 元 (5940 微元)

按项目
  合同模板  0.003120 元
  客户回访  0.002820 元

按模型
  doubao-seed-2.1-lite  0.005940 元

预算: 0.010000 元 -> 正常 (已用 59.4%，预警线 80%)
```

逐行读法：

| 行 | 意思 |
|---|---|
| `记录数: 2` | 这次算了几条用量记录 |
| `总花费` | 全部记录加起来多少钱。括号里是内部记账单位「微元」 |
| `按项目` | 每个项目各花了多少，按首次出现顺序排 |
| `按模型` | 每个模型各花了多少 |
| `预算: ... -> 正常` | 预算判定结果，三态之一：正常 / 预警 / 超支 |

**钱为什么算成这样**（拿「合同模板」举例）：

- 输入 1200 token × 800 微元/千 token ÷ 1000 = **960 微元**
- 输出 800 token × 2700 微元/千 token ÷ 1000 = **2160 微元**
- 合计 **3120 微元** = 0.003120 元

---

## 三、完整用法

```
moon run cmd/main -- <用量记录> <单价表> [预算微元] [--warn 百分比] [--csv | --json] [--no-color] [--check] [--version]
```

### 参数

| 参数 | 必填 | 说明 |
|---|---|---|
| 用量记录 | 是 | `date,project,model,input_tokens,output_tokens`，多条用 `;` 分隔 |
| 单价表 | 是 | `model,input_micro_per_ktoken,output_micro_per_ktoken`，多条用 `;` 分隔 |
| 预算微元 | 否 | 整数。**1 元 = 1,000,000 微元**，`1000` 就是 0.001 元 |
| `--warn 百分比` | 否 | 用到预算的百分之几开始预警，如 `--warn 80`；只接受 `0`–`100` 的整数，越界直接报错（退出码 3），不静默截断 |
| `--csv` | 否 | 报表末尾追加 CSV 段，方便粘进 Excel |
| `--json` | 否 | 只输出单行 JSON（以换行结尾），供脚本/看板解析；可与 `--check`、`--warn` 组合；不能与 `--csv` 同用；错误也输出 JSON，退出码不变 |
| `--no-color` | 否 | 关掉横幅颜色，**重定向到文件时建议加** |
| `--version` | 否 | 打印版本号与仓库地址后退出，不看报表 |
| `--check` | 否 | 调用前预算检查：把每条记录当上限估算，`0` 放行 / `2` 拦停 / `3` 输入有误；需要同时给预算；不能与 `--csv` 同用 |

> 所有选项都必须写在 `--` 之后。写在前面时，选项会连同后面那个 `--` 一起原样传给程序，程序把字面量 `--` 当成选项名，报 `错误: 未知选项: --`（退出码 3）。`moon run cmd/main --warn 80 -- ...` 和 `moon run cmd/main --csv -- ...` 实测都是这个报错。

> 数值约束：token 数、单价、预算都必须是非负整数，token 上限 1,000,000,000、单价上限 1,000,000 微元/千 token；超出上限、填了多余的位置参数或单价表对同一模型重复报价都会直接报错（退出码 3），不会被静默丢弃、选错价格或算成负数。金额与中间乘积全程用 Int64（单条大额不再有 2,147.48 元的 Int32 溢出上限）；累计金额另设上限 **9,223,372,036,854,775 微元（约 92.23 亿元）**，触顶同样报错而不是回绕成负数导致预算误放行。
>
> 参数与文本约束：不给任何参数会打印用法并返回 `0`；给了位置参数但不足两个（或 `--check` 缺用量/单价/预算）返回 `3`，不会再「打印用法却报成功」。日期、项目名、模型名必须非空，且不允许 C0/C1 控制字符、双向文本控制符、行分隔符或 BOM；错误信息和报表会把危险字符替换成 `?` 后输出。`--check` 与 `--csv` 互斥，`--json` 与 `--csv` 也互斥（均报错退出码 `3`）；显式带 `--json` 但缺少必填位置参数时同样输出错误 JSON 并返回 `3`。程序自己生成的预警/超支横幅颜色不属于用户输入，仍可用 `--no-color` 关闭；`--json` 模式不输出横幅、CSV 或 ANSI 颜色。

两个数值列的单位都是「**微元 / 千 token**」，数值等于「**元 / 百万 token × 1000**」。示例里的 `800 / 2700` 就是豆包 `doubao-seed-2.1-lite` 的官方价 0.80 元 / 2.70 元（每百万 token），人民币计价。

> 两点提醒：一是**币种**，部分厂商官方标价是美元，直接填进去算出来的就是美元而非人民币；
> 二是**缓存命中价**通常远低于未命中价（豆包 lite 命中缓存时输入约 0.16 元 / 百万，是未命中的两成），本工具只有「输入 / 输出」两列，需要先折算成加权均价再填。
> 厂商调价后只改这一串数字，不用重新编译。

### 调用前拦停（`--check`）

事后报表只能告诉你「已经花了多少」。要在**花钱之前**停下，得先回答一个问题：这次调用最多会花多少？调用前拿不到真实的输出 token 数，唯一能确定的上限是接口参数 `max_tokens`，所以 `--check` 这样估：

- **已发生的调用**照常写成记录，填日志或接口返回的真实 `input_tokens` / `output_tokens`；在 `--check` 里也统一用 `cost_micro_upper` 向上取整估算（比普通报表的向下取整更保守：普通报表未超支，不代表检查一定放行）；
- **本次待发起的调用**再追加一条记录：`input_tokens` 填用对应模型分词器事先数出来的输入 token 数（包含 system、工具定义、历史消息等全部输入），`output_tokens` 就填这次请求的 `max_tokens` 上限；
- 工具把每条记录按 `cost_micro_upper` 估算（输入、输出各自向上取整，只会多算不会少算），加起来就是最坏花费；
- 最坏花费 **大于** 预算 → 打印「拦停」并返回退出码 `2`；**小于等于**预算 → 打印「放行」并返回退出码 `0`；缺预算或输入有误 → 退出码 `3`。传了 `--warn` 时，最坏花费达到预警线只多打一行提示，仍然放行（退出码 `0`）。

例子：已经花掉 3120 微元，本次调用输入 2000 token、`max_tokens 800`，单价 `800 / 2700`，总预算 10000 微元（0.01 元）：

```bash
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

把这次请求的 `max_tokens` 改成 2000（记录末位），最坏花费变成 10120 微元，超出预算 120 微元，退出码变 `2`：

```
usagecost 调用前预算检查
记录数: 2
最坏花费: 0.010120 元 (10120 微元)
预算: 0.010000 元
结论: 拦停，最坏花费超出预算 0.000120 元，不要发起调用
```

接进脚本时**不要只看 stdout，要看退出码**；只有放行才真正发请求，调用完拿接口返回的真实 token 数记一条账，下一次估算再用更新后的累计：

```bash
if moon run cmd/main -- --check "$SPENT_AND_PLANNED" "$PRICE" "$BUDGET" >/dev/null; then
  call_model                       # 退出码 0：放行，才真正发起调用
  append_actual_usage_to_log       # 调用后用接口返回的 usage 记账
else
  echo "最坏情况会超预算，已拦停，不发起调用" >&2
fi
```

> 边界说清楚：工具本身不调用模型、不联网、不自带分词器。`input_tokens` 要你用对应模型的分词器或厂商的 token 计数接口事先拿到；`max_tokens` 是你在请求里设置的上限。账单上限只能按 `max_tokens` 估，所以拦停是**保守的**（宁可多估、提前停，不会少估放行）。调用后真实花费仍以接口返回的 `usage` 为准记账。

### 预算三态

不给 `--warn` 只有「正常 / 超支」两态；给了 `--warn` 变三态，判定优先级 **超支 > 预警 > 正常**：

```
预算: 0.010000 元 -> 正常 (已用 59.4%，预警线 80%)
预算: 0.010000 元 -> 预警 (已用 59.4%，预警线 50%)
预算: 0.005000 元 -> 超支 (已用 118.8%，预警线 80%)
```

细节：

- 花费**正好等于**预算 → 不算超支
- 花费**正好等于**预警线 → 算预警
- 已用比例保留一位小数并**向下截断**，不会把没花到的钱说成花到了
- 预算填 `0` 视为没有预算：只判超支，不打印占比（0 做分母没有意义）

### 预警横幅

触发预警或超支时，报表末尾会多出一块醒目横幅（黄色 = 预警，红色 = 超支）：

```
============================================================
  [预警] 已用 59.4%，预警线 50%，距预算还剩 0.004060 元
============================================================
```

边框只用等号、**没有右侧竖线**——这是刻意的：中文是双宽字符，画右边框必然对不齐。

### 退出码

可以直接拿来做 CI 卡点：

| 退出码 | 含义 |
|---|---|
| 0 | 正常（`--check` 下为放行） |
| 1 | 预警（仅事后报表；`--check` 下预警只提示、仍返回 0） |
| 2 | 超支（`--check` 下为拦停） |
| 3 | 输入有误（参数缺失/非法、重复报价、累计越界等） |

> 退出码口径：`moon run cmd/main` 不带任何参数只打印用法，返回 `0`；带了参数却不足两个位置参数返回 `3`；`--version` 单独打印版本返回 `0`。脚本中请按实际退出码判断，只有 `0` 才放行或视为成功。

```bash
# 超支就让构建失败
moon run cmd/main -- "$U" "$P" 5000 --warn 80 || echo "预算吃紧，构建不通过"
```

### 输入宽容度

手工粘长参数容易带出输入法状态，下面这些都能正常解析，不用逐字重敲：

- 全角逗号 `，`、全角分号 `；`
- 字段两侧的空格、制表符（会被 `trim` 去掉；字段**内部**的制表符等控制字符会按上面的文本约束拒绝）
- 用**换行**代替 `;` 分隔多条记录
- 末尾多余的 `;` 或 `；`

```bash
# 全角逗号 + 多余空格 + 末尾多余分号，照样出报表
moon run cmd/main -- "2026-12-05， 合同模板 , doubao-seed-2.1-lite , 1200 , 800 ；" "doubao-seed-2.1-lite，800，2700" 10000
```

### CSV 输出

加 `--csv` 后末尾多一段：

```
key,amount_micro,amount_yuan
合同模板,3120,0.003120
客户回访,2820,0.002820
```

复制这段存成 `.csv` 直接能被 Excel 打开。

`key` 列会按 RFC 4180 转义：含逗号、双引号、换行时用双引号包住，内部双引号成对写；首个非空白/非控制字符是 `=` `+` `-` `@` 的项目名、或开头为制表符/回车/换行等控制符的字段，会在最前面补一个单引号（例如项目名 `=1+1` 写出为 `'=1+1`，` =1+1` 写出为 `' =1+1`），避免 Excel 打开时把它当公式执行。数值两列由整数格式化得到，不含用户文本。CLI 路径本身还会拒绝项目名中的控制字符，两层防护互不替代。`--check` 与本功能互斥，不会静默忽略 `--csv`。

### JSON 输出（`--json`）

`--json` 把同一次计算的结果输出为**恰好一行 JSON + 换行**，不打印标题、颜色或 CSV；退出码与文本模式完全一致（`0` 正常/放行、`1` 预警、`2` 超支/拦停、`3` 输入有误）。金额始终由整数微元计算：`*_micro` 是 Int64 整数，`*_yuan` 是固定 6 位小数的字符串，不经过浮点，也不会出现科学计数法。

普通报表：

```bash
moon run cmd/main -- --json \
  "2026-12-05,合同模板,doubao-seed-2.1-lite,1200,800;2026-12-05,客户回访,doubao-seed-2.1-lite,1500,600" \
  "doubao-seed-2.1-lite,800,2700" 10000 --warn 80
```

```json
{"schema_version":1,"mode":"report","records":2,"total_micro":5940,"total_yuan":"0.005940","by_project":[{"key":"合同模板","amount_micro":3120,"amount_yuan":"0.003120"},{"key":"客户回访","amount_micro":2820,"amount_yuan":"0.002820"}],"by_model":[{"key":"doubao-seed-2.1-lite","amount_micro":5940,"amount_yuan":"0.005940"}],"budget":{"limit_micro":10000,"limit_yuan":"0.010000","verdict":"normal","warn_percent":80,"used_percent":"59.4%"}}
```

字段说明（`schema_version` 当前为 `1`）：

| 字段 | 说明 |
|---|---|
| `mode` | `"report"` 普通报表或 `"check"` 调用前检查 |
| `records` | 用量记录条数 |
| `total_micro` / `total_yuan` | 报表总花费，整数微元 / 定点字符串 |
| `by_project` / `by_model` | 聚合数组，按 key 在用量记录中首次出现的顺序排列；元素为 `{key, amount_micro, amount_yuan}` |
| `budget` | 未传预算为 `null`；否则为 `{limit_micro, limit_yuan, verdict, warn_percent, used_percent}`。`verdict` 是 `normal` / `warn` / `over`；预算为 0 时 `used_percent` 为 `null`，其余为一位小数的百分比字符串（如 `"59.4%"`） |

调用前检查（把预算改成 `5000` 时 `--warn 80` 触发 `warning`；预算 `450` 时最坏花费恰好等于预算仍放行）：

```bash
moon run cmd/main -- --json --check \
  "2026-12-05,合同模板,doubao-seed-2.1-lite,1000,500" \
  "doubao-seed-2.1-lite,150,600" 450 --warn 100
```

```json
{"schema_version":1,"mode":"check","records":1,"worst_micro":450,"worst_yuan":"0.000450","limit_micro":450,"limit_yuan":"0.000450","decision":"allow","delta_micro":0,"delta_yuan":"0.000000","warn_percent":100,"warning":true}
```

| 字段 | 说明 |
|---|---|
| `mode` | 固定 `"check"` |
| `records` | 参与最坏估算的记录数（含本次计划的调用） |
| `worst_micro` / `worst_yuan` | 按上限估算的最坏花费 |
| `limit_micro` / `limit_yuan` | 预算 |
| `decision` | `"allow"`（退出码 0）或 `"block"`（退出码 2） |
| `delta_micro` / `delta_yuan` | `limit - worst`；超支时为负数，例如 `-50` / `"-0.000050"` |
| `warn_percent` / `warning` | 传入的预警线；是否达到预警线。超支时 `warning` 恒为 `false`（先判超支），预警仍放行 |

错误也遵守同一外壳，正常错误退出码为 `3`：

```json
{"schema_version":1,"error":"--json 不支持与 --csv 同时使用；请分开选择输出格式"}
```

```json
{"schema_version":1,"error":"需要 <用量记录> <单价表> [预算微元]"}
```

边界：`--json` 不能与 `--csv` 同时出现（任意顺序均报错）；`--version` 保持短路径，只打印文本版本与仓库地址；显式 `--json` 且未提供位置参数时输出缺参错误 JSON 并返回 `3`（完全无参数仍显示用法并返回 `0`）。JSON 字符串会转义引号、反斜杠与所有控制字符；报表/错误中来自用户的危险字符仍先按文本模式规则清理。脚本可直接 `json.loads(stdout)`，但控制流请以进程退出码为准。

---

## 四、怎么把真实账单变成参数

程序只认上面那两串文本，所以思路是「先把日志里的数字抽出来，拼成字符串」。

比如你手上有一份这样的日志：

```
2026-12-05 合同模板 doubao-seed-2.1-lite in=1200 out=800
2026-12-05 客户回访 doubao-seed-2.1-lite in=1500 out=600
```

手工拼成：

```
2026-12-05,合同模板,doubao-seed-2.1-lite,1200,800
```

多条就用 `;` 连起来。字段顺序固定：**日期, 项目, 模型, 输入 token, 输出 token**。

价格表同理，改价格就改这一串，**不用重新编译**：

```
doubao-seed-2.1-lite,800,2700
```

更多可直接复制的场景见 [`examples/README.md`](examples/README.md)。

### 与 Excel 对账三步法

工具算出来的钱，最终要能和厂商账单对上，否则没有意义。三步就能核完：

**第 1 步：导出。** 报表命令加 `--csv`，输出末尾会多一段纯 CSV，把它复制出来存成 `usage.csv`（也可以直接 `| tail -n +N` 截取，或整段重定向后再删掉报表部分）：

```bash
moon run cmd/main -- "$USAGE" "$PRICE" --csv
```

注意 CSV 只有三列、且**只按项目聚合**（`key,amount_micro,amount_yuan`），不含按模型与总计。要按模型对账，就把项目名换成模型名再跑一次。

**第 2 步：在 Excel 里复核合计。** 打开 `usage.csv`，A 列是 key、B 列是微元：

| 单元格 | 公式 | 应该等于 |
|---|---|---|
| 总微元 | `=SUM(B:B)` | 报表里的「(xxxxx 微元)」，必须逐位相同 |
| 单项 | `=SUMIF(A:A,"客户回访",B:B)` | 按项目那一行的小计 |
| 折元 | `=SUM(B:B)/1000000` | 报表里的「总花费 x.xxxxxx 元」 |

对得上就说明汇总环节没问题 —— 因为金额全程是整数微元，不存在浮点误差，**对不上就是真有 bug，不是精度问题**。

**第 3 步：和厂商账单比。** 把账单金额换算成微元（元 × 1,000,000 取整），再和本工具合计相减。差额正常是 0；有差额先查是不是漏了记录，再查下面三个口径坑。

**三个最容易算错的口径**

1. **缓存命中价。** 豆包 lite 未命中输入 0.80 元 / 百万，官方价格表里的缓存命中价是 **0.16 元 / 百万**，只有五分之一。本工具只有「输入 / 输出」两列，命中部分必须**先折算成加权均价**再填，否则会把钱算多。
2. **币种。** 有的厂商标价是美元。直接填进去，工具打印的「元」其实是美元；要做人民币对账，得先按汇率折一次，且价格表里只能有一种币种。
3. **分段计价。** 像 `Doubao-Seed-2.0-pro` 按输入长度分档（`[0,32]` / `(32,128]` / `(128,256]`），同一个模型有三档单价。本工具一行只能填一档，所以分段场景要么**按档拆成多个"模型名"**分别记，要么先算加权均价。

---

## 五、常见问题

**Q：我没有装 git，还能跑吗？**

能，而且这是推荐路径——只要你不打算参与开发，**完全不需要 git**。

1. 浏览器打开 <https://github.com/3443476766/usagecost> → 点绿色 `Code` → `Download ZIP`；
2. 解压，得到 `usagecost-main` 文件夹；
3. 在这个文件夹里执行 `moon test`，看到 `92 passed` 就成功了。

命令行版：`curl -L -o usagecost.zip https://codeload.github.com/3443476766/usagecost/zip/refs/heads/main && unzip usagecost.zip && cd usagecost-main`。当前仓库的 ZIP 解压目录里 `moon test` 92/92 通过，报表输出与 README 一致。ZIP 里已经包含 `LICENSE`、两份 README、全部源码和示例，没有任何东西需要额外下载。

**Q：中文变乱码，或者多行报表挤成一行。**

Windows 控制台默认 GBK 解码，而 `moon` 输出 UTF-8，字节错位会把换行符都吃掉。三条路：

- 用 `run_demo.bat`（已内置 `chcp 65001`）
- cmd 里先执行 `chcp 65001`
- PowerShell 里先执行 `[Console]::OutputEncoding = [System.Text.Encoding]::UTF8`
- 或者直接用 Git Bash，没这个问题

**Q：`moon run cmd/main -- ...` 报 `failed to resolve path`。**

不在项目根目录。`cd` 到能看到 `moon.mod` 的那一层。注意两种拿代码方式的目录名不同：ZIP 解压是 `usagecost-main`，`git clone` 是 `usagecost`，`cd` 错就进不去。用 `ls` / `dir` 看到 `moon.mod` 才算对。

**Q：把 `--warn 80` / `--csv` / `--json` / `--no-color` / `--check` 写在 `--` 前面，报 `错误: 未知选项: --`。**

`moon run` 会把 `--` 之前的选项和后面那个 `--` 一起原样传给程序，程序按自己的参数规则把字面量 `--` 当成选项名，于是报 `未知选项: --` 并以退出码 3 结束。把 `--warn` / `--csv` / `--json` / `--no-color` / `--check` 全部写到 `--` 后面即可（`moon run cmd/main -- <用量记录> <单价表> [预算] --warn 80`）。

**Q：`--check` 为什么还要我自己数输入 token？它不能自己数吗？**

不能。本项目是纯离线的算术库，默认 wasm 目标，不带任何厂商的分词器，也不调用接口。输入 token 数请用对应模型的分词器（或厂商的 token 计数接口）事先算好；输出 token 数调用前无法知道，所以用请求里的 `max_tokens` 上限做最坏估算。如果 `max_tokens` 设得比实际大，估算就会偏保守，这是为了避免超预算刻意选的。

**Q：报错说 `usage line needs 5 fields ... got N`。**

这条用量记录字段数不对。错误信息会把**原始行**和**实际字段数**都打出来，照着补逗号就行：

```
错误: usage line needs 5 fields (date,project,model,input_tokens,output_tokens), got 1: bad
```

**Q：报错说 `unknown model: xxx`。**

单价表里没这个模型。给价格表补一行，或者检查模型名是否拼错（名字必须完全一致，区分大小写）。

```
错误: unknown model: doubao-seed-2.1-lite
```

**Q：输出里有一堆 `[33m` `[0m` 之类的东西。**

那是颜色转义码，被重定向到文件或粘贴进聊天框时就会露出来。加 `--no-color`。

**Q：能不能直接读 `.csv` 文件？**

当前版本不行，只从命令行参数读。原因是 MoonBit 的文件读写只在 native 后端可用，而 native 编译需要系统 C 编译器；为了让「下载或克隆下来一条命令就能跑」在任何机器上都成立，刻意只依赖命令行参数。超大批量数据可以先用任意脚本抽成几行参数。

**Q：会联网吗？会调用模型 API 吗？需要配 Key 吗？**

都不会，都不需要。它是纯离线的算术程序。

---

## 六、项目结构

```
usagecost/
├── moon.mod                  模块声明（名字、版本、许可、描述）
├── moon.pkg                  根包依赖声明
├── usagecost.mbt             核心库：解析 / 计价 / 归集 / 判定 / 格式化
├── usagecost_test.mbt        核心库黑盒测试（32）
├── usagecost_proptest_test.mbt 确定性性质测试（4，无需第三方依赖）
├── cmd/
│   ├── main/                 命令行可执行包
│   │   ├── args.mbt          用法文本、预算/参数解析
│   │   ├── report.mbt        报表与调用前检查的数据构建（含 --json 分支）
│   │   ├── render.mbt        文本 / JSON / CSV 渲染
│   │   ├── main.mbt          run() 与 main() 入口
│   │   └── main_wbtest.mbt   命令行白盒测试（53，逐字比对输出）
│   └── web/                  wasm-gc 数值桥接（foreign_library，无 JS glue）
│       ├── main.mbt          reset / push_char / run / get_len / get_byte
│       └── main_wbtest.mbt   JSON 口径与错误路径测试（3）
├── web/                      零依赖静态演示：index.html / styles.css / app.js
├── scripts/build-web.sh      构建 wasm-gc 并生成 web/usagecost.wasm
├── docs/
│   ├── ARCHITECTURE.md       模块边界、数据流、WASM 接口与设计取舍
│   └── assets/web-demo.png   浏览器演示截图
├── CHANGELOG.md              按版本记录新增、修复与兼容性说明
├── examples/README.md        可直接复制的命令行场景
├── run_demo.bat              Windows 一键演示（自动切 UTF-8）
├── run_demo.sh               Linux / macOS / Git Bash 一键演示
├── .github/workflows/
│   ├── stable_check.yml      CI：Linux/Windows 检查、wasm/js/wasm-gc 构建、测试、覆盖率
│   └── pages.yml             从源码重建 WASM 并部署静态站点到 GitHub Pages
├── .githooks/pre-commit      本地提交前检查
├── .gitattributes            行尾规则（文本 LF，批处理 CRLF）
└── LICENSE                   Apache-2.0
```

想只看核心逻辑，读 `usagecost.mbt`；想只看怎么用，读 `cmd/main/args.mbt` 里的 `print_usage`；想看架构与数据流，读 [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)。

![usagecost 浏览器演示：输入用量与单价，查看成本、预算进度和项目/模型归集](docs/assets/web-demo.png)

---

## 七、如何验证（评测视角）

三条命令，全程不联网、不要 Key、不用装额外东西：

```bash
moon test                                                        # 92 个测试全绿
moon run cmd/main                                                # 打印用法
moon run cmd/main -- "2026-12-01,a,m,1000,500" "m,150,600" 1000  # 打印报表
```

想验证浏览器演示同款的 WASM 产物（需要 Node.js 18+ 与本机 MoonBit 工具链）：

```bash
bash scripts/build-web.sh     # 重新编译 wasm-gc 并复制到 web/usagecost.wasm
node scripts/smoke-web.mjs    # 对真实 WASM 跑 7 项集成冒烟
python -m http.server -d web 8000   # 浏览器打开 http://127.0.0.1:8000/
```

相同输入多次运行，输出**逐字一致**——报表文本本身就是断言对象，写在 `cmd/main/main_wbtest.mbt` 里。

**测试与 CI 覆盖了什么**

- **92 个离线测试**（无需网络、无需密钥）：核心库黑盒测试 32 个、确定性性质测试 4 个、命令行白盒测试 53 个、WASM 桥接测试 3 个，覆盖解析、宽容输入、Int64 整数计价（含 795,365 token 大额不溢出）、上限估算向上取整、归集、预算三态与边界（正好等于预算、正好等于预警线、预算为 0、预警线 0/100）、已用比例（含极端比例不溢出）、逐条取整边界、CSV 转义与公式注入防护、负数/非整数/超上限拒绝、多余位置参数报错、参数解析与报错文案、`--check` 的放行 / 拦停 / 缺预算 / 预警只提示四种路径。`0.1.4` 补了重复报价拒绝、标签控制符/双向控制符拒绝与终端清理、CSV 前导空白公式注入、累计金额上限（4611 条可通过、4612 条拒绝且报表与 `--check` 一致）、越界 `--warn`、`--check --csv` 互斥、单位置参数退出码 3、无参数退出码 0 与版本号同步测试。`0.1.5` 新增 6 个测试，逐字核对普通报表 JSON 及转义、错误外壳与检查各分支。`0.1.6` 的性质测试用固定种子 LCG 生成数百组用例，验证上限估算与精确计价的误差界、归集金额守恒与首现顺序、预算判定互斥、终端清洗幂等；WASM 桥测试验证报表 JSON 与 CLI 口径逐字一致、预警放行及非法输入。
- **核心库行覆盖 100%**：rc3 工具链下 `moon coverage analyze` 显示根库 `usagecost.mbt` 零未覆盖。当前报告总计 60 条未覆盖，分布在 CLI 拆分后的 `args.mbt` 1 条、`main.mbt` 19 条、`render.mbt` 2 条、`report.mbt` 6 条（主要是入口/终端输出版与防御性兜底），以及 `cmd/web/main.mbt` 的 32 条（浏览器桥测试只覆盖常用 JSON 分支，不追求逐行覆盖）。这些边界由 CLI 集成冒烟和浏览器交互检查补位；CI 覆盖率报告只打印汇总、不设门槛，不把静态行覆盖当作端到端测试。
- **CI**（`.github/workflows/stable_check.yml`）在 ubuntu / windows 两个平台分别执行：`moon check --deny-warn` → `moon build --target wasm` → `moon build --target js` → `bash scripts/build-web.sh`（wasm-gc 演示产物）→ `node --check web/app.js` → `node scripts/smoke-web.mjs`（对真实 WASM 断言 7 项接口/报表/检查/错误路径）→ `moon fmt` 后 `git diff --exit-code`（防漏格式化）→ `moon test`（wasm / js / release 三轮）→ `moon coverage analyze`。另有 `.github/workflows/pages.yml` 在 main 更新或手动触发时重建 WASM、校验 JS 语法、执行同一份 WASM 冒烟并把 `web/` 发布到 GitHub Pages。GitHub 托管的 macOS arm64 公共 runner 容量不稳定，未列为必过 CI；Linux/macOS/Git Bash 手动运行方式仍见上文。

### 作为依赖库使用（最小示例）

也可以不跑命令行，把核心库当普通 MoonBit 依赖用。新建任意 MoonBit 项目，然后：

```bash
moon add 3443476766/usagecost
```

在要使用它的包里的 `moon.pkg` 声明导入：

```moonbit
import {
  "3443476766/usagecost",
}
```

然后在你自己包的 `.mbt` 源码里写（内联 `test` 块或普通函数都行）：

```moonbit
test "最小样例：两行文本算出一笔花费并做预算判定" {
  let u = @usagecost.parse_usage_line(
    "2026-12-05,合同模板,doubao-seed-2.1-lite,1200,800",
  )
  let p = @usagecost.parse_price_line("doubao-seed-2.1-lite,800,2700")
  // 1200*800/1000 + 800*2700/1000 = 960 + 2160 = 3120 微元
  assert_eq(@usagecost.cost_micro(u, p), 3120)
  assert_false(@usagecost.verdict(3120, 10000).over)
  assert_true(@usagecost.verdict(3120, 3000).over)
}
```

运行 `moon test` 即可看到通过（`moon check --deny-warn` 也能过）。提示：如果只在 `*_test.mbt` 里调用、主包源码完全没用到，`--deny-warn` 会把这条 import 报成 `unused_package`；把调用放进普通 `.mbt` 即可（上面这段我们已在独立项目里从 mooncakes.io 拉取后实跑验证）。

---

## 八、设计取舍

**为什么用整数微元存金额。** 浮点累加会产生 `0.1 + 0.2 != 0.3` 这类误差，账目对不上时无法判断是算法错还是精度错。统一成整数微元后，任何一次汇总都能逐位复核。

**为什么核心函数不碰 IO。** `(用量, 价格) -> 金额` 这类函数不读时间、不读文件、不发请求，给定输入必然得到同一输出，所以能脱离运行环境断言，测试也不用 mock。

**为什么价格表外置。** 模型调价频繁，写死在代码里意味着每次调价都要重新编译发版。放到外部文本后，改一行即可。

**为什么用百分比而不是绝对金额做预警线。** 换预算时不用重新算预警值，`--warn 80` 在任何预算下都表示「用到八成」。

---

## 九、已知局限

- **不自带分词器。** 普通报表只读取记录里已有的 token 数值；`--check` 的输入 token 数也要调用方先用对应模型的分词器或厂商计数接口算好。`--check` 是在没有发起调用的情况下按 `input_tokens`（分词器计数）+ `output_tokens`（填 `max_tokens` 上限）做最坏估算，不代表实际花费；调用后真实输出以接口返回的 `usage` 为准记账。
- **`--check` 是保守上限，不是精确预测。** 它逐条向上取整（可能比精确值多几微元），并且依赖你填的 `max_tokens` 与输入 token 计数正确；`max_tokens` 填得偏大只会更保守。它也不知道厂商的分档计价、缓存命中或阶梯折扣，这些仍按前文的口径先折算成单价。`--check` 不支持 `--csv`。
- 不做汇率换算，价格表须与账单币种一致
- 不自动更新价格表，需人工维护
- 参数长度受命令行长度限制，超大批量建议后续版本支持按文件路径读取
- 不做多用户 / 多租户隔离
- **数值有明确上限，超过就报错而不是溢出。** token 数、单价、预算都要求非负整数；单条 token 数上限 1,000,000,000、单价上限 1,000,000 微元/千 token（1000 元/千 token），超出直接报错（退出码 3）。金额与 `token × 单价` 的中间乘积全程 Int64，`0.1.2` 起 795,365 输出 token @2700 算出 `2.147485 元 (2147485 微元)`，不再像 `0.1.1` 那样因 Int32 溢出翻成负数；已用比例也在 Int64 内计算（2,268,000 微元 / 1 微元显示 `226800000.0%`）。`0.1.4` 起累计金额上限为 9,223,372,036,854,775 微元（约 92.23 亿元），超出返回错误而不是绕回；同一模型重复报价、标签含控制字符/双向控制符、`--check --csv`、越界 `--warn` 都会明确报错。人工填写的单价与 token 记录本身是否真实、完整，程序无法校验。
- **逐条向下取整，小额记录会被算成 0。** 计算式是 `token × 单价 ÷ 1000` 的整数除法，输入与输出**各自整除一次、各自向下取整**，所以每条记录最多比精确值少近 2 微元（不是 1 微元）。**没有「最少算 1 微元」的保底**：例如输入、输出各 1 token，单价 999 微元/千 token，精确值 0.999 + 0.999 = 1.998 微元，工具记为 0 微元。这是刻意的：宁可少算也不虚报，总量上误差可忽略。
- **CSV 只做字段转义，不是完整表格生成器。** `--csv` 只按项目聚合出三列（`key,amount_micro,amount_yuan`），文本列按 RFC 4180 转义并防公式注入；不包含按模型与总计，需要时请换项目名再跑一次或自己透视。
- **浏览器演示是本地单页工具。** 不保存历史、不上传账单，刷新即回到示例；它复用核心库并复刻 CLI 的 JSON 口径，提供核算与 `--check` 判定，但不暴露 `--csv`、终端颜色等命令行专属选项。浏览器支持 WebAssembly 即可运行；CLI 与 mooncakes 库仍是无浏览器依赖的主交付。
- **JSON 是单文档输出，不是完整可观测性平台。** `--json` 固定输出一个 JSON 对象（`schema_version: 1`）并以换行结束，不分页、不流式、不读文件；错误只有 `error` 字符串而无机器错误码，控制流仍以退出码为准。`by_project` / `by_model` 保持首次出现顺序而非金额排序；`--version` 仍是文本；`--json` 与 `--csv` 互斥。输出不含调用时间戳、请求 ID 等日志字段。

---

## 许可

本项目以 **Apache License 2.0** 授权，全文见 [`LICENSE`](LICENSE)，版权人「3443476766」，年份 2026。

每个手写源码文件开头都带一行机器可读的 SPDX 标识，不必翻 `LICENSE` 也能判定授权：

```moonbit
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 3443476766
```

覆盖范围：`usagecost.mbt`、`usagecost_test.mbt`、`cmd/main/*.mbt`、`run_demo.sh`、`run_demo.bat`、`.githooks/pre-commit`、CI 配置。两个 `pkg.generated.mbti` 由 `moon info` 生成、文件头已写明勿手改，所以不重复署名。

**可以做什么**：商用、修改、再分发、私有化部署，不必公开你的改动。

**必须做什么**：保留版权声明与许可证副本；修改过的文件在文件里注明「已修改」。

**担保**：软件按「现状」提供，不附带任何明示或默示担保，作者不对账单误差、预算误判等使用后果承担责任。

**引用**：论文、汇报或二次开发中提及本项目时，写明仓库地址 `https://github.com/3443476766/usagecost` 与「Apache-2.0」即可。
