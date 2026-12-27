# Changelog

本项目的版本记录。格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循语义化版本；发布以 mooncakes.io 与 GitHub main 分支为准。

## [Unreleased]

### Changed

- **浏览器演示体验重做（仅静态前端与文档，不改库/CLI/WASM ABI）**：首屏加入三步上手卡；示例按钮改为口语化名称并配状态色点；输入区把用法缩成简短引导，新增可展开的「数字看不懂？用示例对一遍」格式说明；调用前检查开关明确标注「最坏情况预测」并在启用时高亮。
- **结果先说人话，再给明细**：新增随状态变色的 `aria-live` 一句话结论横幅。实际账单直接说还剩 ¥ 多少或已经超支多少；调用前预测直接说最坏合计、比预算多/少多少以及能否发起，并给降 `max_tokens`、换模型或提预算的建议。JSON 与复制功能保持不变。
- 摘要卡标题和说明改为「这批用量实际花了 / 总预算用了多少 / 算了几条记录」与「最坏情况下全部合计会花 / 现在能不能发？/ 最坏花费占预算」；移动端加高用量输入框、优化标题断行与表单间距。

### Fixed

- 调用前检查第三张卡改为展示真正的 `worst_micro / limit_micro` 百分比（标题为最坏花费占预算）；旧版标题写预算占用却显示预算上限，语义不一致。

### Verification

- `node --check web/app.js` 与 `node scripts/smoke-web.mjs`（7 项）通过；浏览器逐项点击五组示例，核对一句话结论、徽标、进度与最坏花费，另测无预算、预警放行与非法输入恢复；桌面 1440px 与窄屏 375px 无横向溢出并更新 `docs/assets/web-demo.png`。

## [0.1.6] - 2026-12-27

### Added

- **零依赖浏览器演示**（`web/`）：纯静态 HTML / CSS / JavaScript，无 CDN、无外部字体、无统计脚本；支持用量与单价输入、预算（元）与预警线、核算/检查模式切换、按项目与模型归集、预算进度、错误提示、JSON 复制及移动端布局。
- **`cmd/web` WASM 桥接**：MoonBit 编译到 `wasm-gc`，以数值 ABI 导出 `usagecost_reset`、`usagecost_push_char`、`usagecost_run`、`usagecost_get_len`、`usagecost_get_byte`；返回与 CLI 同口径的单行 JSON，错误同样结构化返回。
- **性质测试**（`usagecost_proptest_test.mbt`）：固定种子 LCG 生成数百组样本，验证上限估算不低于精确值且误差不超过 2 微元、归集金额守恒并保持首次出现顺序、预算判定互斥、终端净化幂等且无控制字符；不引第三方属性测试依赖。
- **工程文档**：`docs/ARCHITECTURE.md` 说明模块边界、数据流与 ABI；本变更日志；浏览器演示截图。
- **自动部署**：`.github/workflows/pages.yml` 在 main 更新或手动触发时重建 wasm-gc、校验 JS 语法并执行真实 WASM 冒烟，再把静态站点发布到由 GitHub Pages 托管的 `gh-pages` 分支；`scripts/build-web.sh` 统一本地与 CI 的构建方式。
- **可复现的发布/安装测试口径**：常规测试增加至 92 个；CI 额外构建 wasm-gc 与浏览器演示产物，并用 `scripts/smoke-web.mjs` 对真实 WASM 做 7 项集成冒烟。

### Changed

- CLI 按职责拆分为 `cmd/main/args.mbt`（用法、预算、参数与配置）、`report.mbt`（核算与检查数据构建）、`render.mbt`（文本/JSON/CSV 渲染）、`main.mbt`（入口与退出码）；对外命令、参数、报表文本、JSON 字段与退出码保持一致。
- `moon.mod` 版本升至 `0.1.6`，模块描述补充归集、预算判定与调用前检查；CLI `--version` 同步。
- CI 注释与文档中的测试计数、源码结构、覆盖率口径同步到当前实现。
- 生成物 `web/usagecost.wasm` 不入库，由构建脚本与 Pages 工作流从源码生成。

### Fixed

- 浏览器演示的预算状态卡片改为读取 JSON 的 `budget.verdict`（`normal` / `warn` / `over`），修复预警与超支示例中金额和进度已变化、标签与状态仍显示「预算内」的问题。

### Verification

- `moon check --deny-warn`、`moon fmt` 稳定无差异；wasm / js / release 三个目标均 92 passed；`bash scripts/build-web.sh` 产出 25,742 字节 wasm-gc，`node --check web/app.js` 与 `node scripts/smoke-web.mjs`（7 项）通过；浏览器实测报表 normal/warn/over、检查 allow/block 与非法输入，另查 390×844 窄屏无横向溢出；覆盖率仅报告，根库无未覆盖行。

## [0.1.5]

### Added

- `--json`：普通报表、`--check` 与错误输出单行 JSON（`schema_version: 1`），金额同时提供整数微元与 6 位小数定点字符串；错误只输出 `error` 外壳，退出码语义不变。
- `--json` 与 `--csv` 互斥；相关 6 个测试覆盖普通/无预算/零预算/预警/超支、字符串转义、错误清理、检查的放行/预警/拦停与 `delta_micro` 正负零。

## [0.1.4]

### Added

- 加固重复报价拒绝、标签控制字符/双向控制符拒绝与终端输出净化、CSV 前导空白公式注入防护、累计金额上限（9,223,372,036,854,775 微元，触顶报错而非回绕）、越界 `--warn` 校验、`--check --csv` 互斥。
- 新增对应边界测试（累计金额 4611 条通过、4612 条拒绝并与 `--check` 一致等）。

## [0.1.3]

### Added

- `--check` 调用前预算检查：把用量记录视作最坏情况上限（`input_tokens` 为计数、`output_tokens` 为 `max_tokens`），逐条向上取整，满足预算则放行（`ALLOW`），否则拦停（`BLOCK`）。

## [0.1.2]

### Changed

- 金额、计价中间乘积与已用比例统一为 Int64，修复 795,365 输出 token 的 Int32 溢出（正确结果为 2,147,485 微元）。
- CSV 输出按 RFC 4180 转义，并防止前导空白/公式字符注入。

## [0.1.1]

### Fixed

- 修复极端预算下「已用比例」计算溢出。

## [0.1.0]

### Added

- 首个公开版本：离线解析 token 用量与单价表，按项目/模型归集成本，输出预算正常/预警/超支三态、文本与 CSV 报表，并提供 MoonBit 核心库与命令行入口。
