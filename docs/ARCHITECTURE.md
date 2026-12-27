# usagecost 架构说明

> 适用版本：0.1.6。目标是用一份可复核的整数算术内核同时服务 MoonBit 库、命令行与浏览器 WASM 演示，不引入第三方依赖。

## 1. 总览

```text
                  ┌──────────────────────────────┐
                  │ usagecost.mbt（根包，纯函数）   │
                  │ 解析 / 计价 / 归集 / 判定 / 净化 │
                  └───────────────┬──────────────┘
                                  │ 公开类型与函数
            ┌─────────────────────┼──────────────────────┐
            ▼                     ▼                      ▼
  MoonBit 调用方          cmd/main（CLI 可执行包）     cmd/web（foreign_library）
  moon add …               args → report → render    字符串缓冲 + 最小 JSON 封装
                                   │                      │ wasm-gc 数值 ABI
                                   ▼                      ▼
                             文本 / CSV / JSON        web/app.js（只做 I/O 与展示）
                                                         │
                                                         ▼
                                                  静态页面 GitHub Pages
```

核心计价只有一份实现。CLI 的报表/检查拼装与 `cmd/web` 的 JSON 输出保持相同字段、金额字符串与判定口径；前端不重新实现任何计费公式，只把输入送入 WASM、读取 UTF-8 JSON 并渲染。

## 2. 核心库 `usagecost.mbt`

- **输入**：`Usage`（日期、项目、模型、输入/输出 token）与 `Price`（模型、输入/输出每千 token 的微元单价）。
- **金额单位**：整数微元，`1 元 = 1,000,000 微元`；金额格式化为固定 6 位小数。
- **精确计价** `cost_micro`：输入、输出分量分别做 `token × 单价 ÷ 1000` 的整数除法（向下取整），再相加；小额记录可能被算成 0 是已知取舍。
- **上限估算** `cost_micro_upper`：两个分量分别向上取整，保证不低于精确值，且每条最多多 2 微元，供 `--check` 做保守决策。
- **归集** `group_sum`：按首次出现顺序汇总同键金额，不丢金额、不改变键的先后。
- **预算判定** `verdict_with_warn`：超支、预警、正常三态互斥；预警阈值为 0 时不预警，达到预算即超支。
- **输入/输出安全**：拒绝重复报价、负数、非整数、越界值与多余位置参数；对终端/JSON 展示的标签做控制字符与双向控制符清理，CSV 做 RFC 4180 转义与公式注入防护。
- **累计上限**：`max_total_micro = 9,223,372,036,854,775` 微元；累计前检查剩余额度，触顶报错而不回绕，避免负数误放行。

根库不读文件、不读时钟、不发网络请求；这使库可以脱离运行环境做确定性测试，也让 CLI 与浏览器的输出可逐字断言。

## 3. CLI 包 `cmd/main`

0.1.6 将原本单文件的顶层声明按职责移动到同一个包内的四个文件；MoonBit 同包私有声明可跨文件访问，因此公有 API、帮助文本与退出码保持不变。

| 文件 | 主要声明 | 职责 |
|---|---|---|
| `args.mbt` | `print_usage`、`parse_budget_text`、`parse_args`、`Config`、`wants_json_flag` | 用法文本、预算微元解析、参数/选项解析（含 `--warn/--csv/--json/--no-color/--check`） |
| `report.mbt` | `split_records`、`add_total`、`compute_report`、`build_report(_json)`、`compute_check`、`build_check(_json)`、`check_or_error(_mode)`、`report_or_error(_mode)` | 从文本记录构造报表或最坏情况检查的结构化数据；错误转成文本/JSON 报告 |
| `render.mbt` | `banner`、`render_report_text`、`render_report_json`、`render_check_text`、`render_check_json`、`json_escape`、`json_string`、`error_report` | 同一结构化结果的不同输出格式；JSON 转义、单行输出、错误外壳 |
| `main.mbt` | `run`、`main`、`version`、`repo_url` | 入口：打印版本/用法，分派到报表或检查，打印结果并返回退出码 |

退出码：`0` 正常（或 `--check` 放行），`1` 预警，`2` 超支（或 `--check` 拦停），`3` 输入有误。`--json` 不改变退出码语义。

## 4. WASM 桥 `cmd/web`

`moon.pkg` 声明 `pkgtype(kind: "foreign_library")` 与 `supported_targets = "wasm-gc+wasm+js"`，导入根库 `3443476766/usagecost` 与 `moonbitlang/core/encoding/utf8`。这是 MoonBit 直接导出的 WebAssembly 模块，不需要 Emscripten、wasm-bindgen 或额外 JS glue。

### 4.1 数值 ABI

| 导出名 | 签名 | 说明 |
|---|---|---|
| `usagecost_reset` | `() -> ()` | 清空三个输入缓冲与上一次输出；实例化后调用一次。 |
| `usagecost_push_char` | `(field: i32, code_point: i32) -> ()` | 追加一个 Unicode 标量到字段：`0` 用量记录、`1` 单价表、`2` 预算（十进制微元文本）；非标量码点或未知字段被忽略。JS 用 `for…of` 按码点遍历，支持中文与 emoji。 |
| `usagecost_run` | `(warn_percent: i32, check_mode: i32) -> i32` | 校验阈值与缓冲输入后计算；`check_mode=0` 出报表 JSON，非 0 出调用前检查 JSON；返回退出码。输出写入内部字节缓冲。 |
| `usagecost_get_len` | `() -> i32` | 上一次输出 UTF-8 字节数。 |
| `usagecost_get_byte` | `(index: i32) -> i32` | 读取输出字节 `0..255`；越界返回 `0`。 |

桥接模块内的 `Report`、`ReportData`、`BudgetInfo`、`CheckData` 等为私有实现；`report` 路径只保留浏览器渲染需要的 JSON 字段（`budget.verdict` 等），不输出 CLI 的终端颜色/报表正文。WEB 层仅调用上述数值函数，不使用 `extern` JS 导入。

### 4.2 一次请求的数据流

```text
用户输入（textarea/输入框）
  → app.js 校验预算元金额并转微元（BigInt 防止 64 位精度丢失）
  → 逐字符调用 usagecost_push_char 填入三个缓冲
  → usagecost_run(warn, checkMode)
      → 解析 → 核心库计价/归集/判定 → 单行 JSON 写入 output_bytes
  → usagecost_get_len / get_byte → Uint8Array → TextDecoder("utf-8")
  → JSON.parse → app.js 按 data.mode / data.budget.verdict / data.decision 渲染
```

- 异步输入用 240 ms 防抖重新计算；预设按钮与复选框立即计算。
- `data.mode === "report"` 时读取 `budget.verdict`（`normal/warn/over`）决定标签和配色；`data.mode === "check"` 时读取 `decision`（`allow/block`）、`worst_*`、`delta_*` 与 `warning`。
- 非法输入返回带 `error` 的 JSON 且退出码 3，页面展示可读的错误信息；其中「调用前检查缺预算」的原 CLI 提示会映射为面向网页表单的说明。
- 文本输出按 UTF-8 解码；所有计算在页面当前实例的内存中完成，不上传、不持久化。

### 4.3 为什么另设 `cmd/web`

CLI 入口读取进程参数并打印彩色文本，依赖 `@env` 与平台 I/O；WASM-GC 浏览器目标只适合纯计算与数值/内存交互。`cmd/web` 因此共享根库的计价函数，把 CLI 的纯逻辑封成最小 JSON 适配层，并以独立 `main_wbtest.mbt` 断言关键路径（报表 JSON 逐字等于 CLI 口径、检查预警放行、非法输入与阈值重置）。它不改变 CLI 包的依赖边界，也不把浏览器运行时带入普通库使用者。

## 5. 静态前端 `web/`

- `index.html`：语义化地标、三步上手卡、带状态色点的口语化示例按钮、可折叠的输入格式说明、既有表单标签与错误区域；结果区有一句话结论横幅（`role="status" aria-live="polite"`）、三张摘要卡、项目/模型明细与可展开的原始 JSON。
- `styles.css`：本地系统字体栈与 CSS 变量；深蓝/琥珀主题、首屏双列与窄屏单列、示例/开关/结论横幅的语义化配色、`prefers-reduced-motion` 降级。
- `app.js`：仅负责 WASM 加载与数值 ABI 调用、输入校验、状态展示、剪贴板复制（失败时回退到隐藏 textarea + `execCommand`）与错误展示。没有业务计费公式；展示层用 `BigInt` 解析内核输出的定点金额字符串，完成「剩余 / 多出」差额、微元注释与分项占比，避免超过 JS 安全整数范围时丢微元。占比与内核 `fmt_percent` 一致按一位小数向下截断，进度条使用同一精确值。实际账单模式突出余额或超支，调用前预测模式突出最坏花费、真实预算占用百分比与放行/拦停结论，五种示例与无预算、预警放行、零预算路径均有对应文案。
- `usagecost.wasm`：由 `scripts/build-web.sh` 从 `moon build --target wasm-gc --release` 的 `_build/wasm-gc/release/build/cmd/web/web.wasm` 复制而来，是生成物（见 `.gitignore`），随 Pages 部署。

本地预览：

```bash
bash scripts/build-web.sh
python -m http.server -d web 8000
# 浏览器打开 http://127.0.0.1:8000/
```

页面通过 HTTP 获取相邻的 `usagecost.wasm`，不要直接以 `file://` 双击打开（浏览器会拦截 fetch）。

## 6. CI、测试与发布

| 工作流/命令 | 内容 |
|---|---|
| `.github/workflows/stable_check.yml` | ubuntu-latest / windows-latest：`moon check --deny-warn`、构建 wasm 与 js、构建 wasm-gc 演示（`scripts/build-web.sh` + `node --check web/app.js` + `node scripts/smoke-web.mjs`）、`moon fmt` 后 diff 必须为空、测试 wasm/js/release、覆盖率仅报告。 |
| `.github/workflows/pages.yml` | push main 或手动触发：安装 MoonBit → 重建 wasm-gc、执行 JS 语法检查与 WASM 冒烟 → 把 `web/`（含生成的 wasm 与 `.nojekyll`）发布到 `gh-pages` 分支，由 GitHub Pages 自动上线。只授予 `contents: write`；`GITHUB_TOKEN` 不用于创建 Pages 站点。 |
| `moon test` | 共 92 个离线测试：根库黑盒 32、性质测试 4、CLI 白盒 53、WASM 桥 3。固定种子 LCG 让随机化测试可重复，失败样本可复现。 |
| `node scripts/smoke-web.mjs` | 对真实 wasm-gc 产物做 7 项集成冒烟：导出 ABI、报表 normal/warn/over、检查 allow/block、结构化错误、非法阈值与 reset。CI 的 Linux / Windows 任务都会在构建后执行。 |
| `moon coverage analyze` | 根库 `usagecost.mbt` 零未覆盖；CLI 入口/终端输出侧与桥接的防御性分支保留为未覆盖行，报告只供趋势参考、不作硬门禁。 |

发布前在干净工作区依次执行检查、格式化、三目标测试、wasm-gc/浏览器冒烟，更新 `moon.mod` 与版本常量、README/CHANGELOG 一致后，提交 main 并 `moon publish`。`web/usagecost.wasm` 不入库，因此任何部署环境都必须先构建。

## 7. 边界与后续方向

- 浏览器演示定位为单页体验，不存历史、不读账单文件；命令行与库仍是主交付。
- 计价只覆盖外置价目表可表达的单价，不含厂商阶梯价、缓存折扣、汇率；这是产品边界而非桥接层问题。
- 若未来增加更多 WASM 导出，应保持 ABI 只传数值/内存、业务逻辑留在 MoonBit，并扩充 `cmd/web/main_wbtest.mbt` 与浏览器冒烟用例。
- 性能上输入通过逐字符调用传入，适合交互式账目规模；超大批量仍建议走 CLI 或拆批，不应把页面变成流式处理平台。
