// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 3443476766

///|
/// 把 `a;b;c` 这样的记录串切成一条条记录，跳过空段。
/// 除半角分号外，也接受全角分号和换行，方便直接把多行内容粘进参数。
fn split_records(text : String) -> Array[String] {
  let out : Array[String] = []
  for line in text.split("\n") {
    for half in line.split("；") {
      for part in half.split(";") {
        let t = part.trim()
        if t != "" {
          out.push(t.to_owned())
        }
      }
    }
  }
  out
}

///|
/// 一份报表：正文 + 退出码。
/// 退出码约定：0 正常，1 预警，2 超支，3 输入有误。
struct Report {
  text : String
  code : Int32
}

///|
/// 报表的结构化结果。文本、CSV 与 JSON 都从同一份计算结果渲染，
/// 避免不同输出格式各自计费一遍而产生口径漂移。
struct ReportData {
  records : Int32
  total_micro : Int64
  by_project : Array[(String, Int64)]
  by_model : Array[(String, Int64)]
  budget : BudgetInfo?
  code : Int32
}

///|
struct BudgetInfo {
  limit_micro : Int64
  verdict : String
  warn_percent : Int32
  used_percent : String?
  over : Bool
  warn : Bool
}

///|
struct CheckData {
  records : Int32
  worst_micro : Int64
  limit_micro : Int64
  over : Bool
  warning : Bool
}

///|
/// 累计金额上限：保证 `total * 1000`（比例格式化）和后续加法不溢出 Int64。
/// 约 92.23 亿元；正常账单远低于此，触顶时明确报错而不是回绕成负数。
let max_total_micro : Int64 = 9223372036854775L

///|
/// 带溢出检查的求累加，防止总花费或最坏花费翻负后误放行。
fn add_total(total : Int64, cost : Int64) -> Int64 raise {
  if cost > max_total_micro - total {
    raise Failure(
      "累计金额超出支持范围（上限 " +
      max_total_micro.to_string() +
      " 微元），请拆分记录后重试",
    )
  }
  total + cost
}

///|
/// 横幅的上下边框。抽成常量，避免正文拼接时重复书写。
let banner_rule : String = "============================================================\n"

///|
/// 预警 / 超支时打印的醒目横幅，用等号框住，不依赖边框对齐。
fn banner(
  limit_micro : Int64,
  spent_micro : Int64,
  warn_percent : Int32,
  warn : Bool,
  color : Bool,
) -> String {
  let line = banner_rule
  // 预算为 0 时百分比没有意义（0/0），直接说明，不打印「已用 0.0%」这种自相矛盾的话。
  let used = if limit_micro == 0L {
    "预算为 0"
  } else {
    // fmt_percent 自带百分号，这里不要再补一个
    "已用 " + @lib.fmt_percent(spent_micro, limit_micro)
  }
  let body = if warn {
    "  [预警] " +
    used +
    "，预警线 " +
    warn_percent.to_string() +
    "%，距预算还剩 " +
    @lib.fmt_micro(limit_micro - spent_micro) +
    " 元\n"
  } else {
    "  [超支] " +
    used +
    "，超出 " +
    @lib.fmt_micro(spent_micro - limit_micro) +
    " 元\n"
  }
  if color {
    let code = if warn { "\u{1b}[33m" } else { "\u{1b}[31m" }
    code + line + body + line + "\u{1b}[0m"
  } else {
    line + body + line
  }
}

///|
/// 打印用法说明。
fn print_usage() -> Unit {
  println("usagecost - LLM 用量成本核算")
  println("")
  println("用法:")
  println(
    "  moon run cmd/main -- <用量记录> <单价表> [预算微元] [--warn 百分比] [--csv] [--json] [--no-color] [--check]",
  )
  println("")
  println(
    "用量记录: date,project,model,input_tokens,output_tokens，多条用 ; 分隔",
  )
  println(
    "单价表  : model,input_micro_per_ktoken,output_micro_per_ktoken，多条用 ; 分隔",
  )
  println("预算    : 可选，单位微元（1 元 = 1000000 微元）")
  println(
    "--warn  : 可选，达到预算的百分之几就预警，例如 --warn 80",
  )
  println("--csv   : 可选，在报表末尾追加 CSV 便于二次处理")
  println(
    "--json  : 可选，只输出单行 JSON（字段与示例见 README）；不能与 --csv 同用",
  )
  println("--no-color: 可选，关闭预警横幅的终端颜色")
  println("--version : 可选，打印版本号与仓库地址后退出")
  println(
    "--check   : 可选，调用前预算检查：把用量当上限估算，0 放行 / 2 拦停 / 3 输入有误",
  )
  println("")
  println(
    "调用前拦停: 已发生用量照常传；本次待发起的调用再追加一条，input_tokens 填 tokenizer 计数，",
  )
  println(
    "            output_tokens 填 API 的 max_tokens（调用前唯一可确定的上限），预算填总预算，",
  )
  println(
    "            加 --check。退出码 2 就表示最坏情况要超预算，脚本此时不要发起调用。",
  )
  println("")
  println(
    "输入宽容度: 全角逗号/分号、字段两侧空格、换行分隔、末尾多余分隔符均可接受",
  )
  println(
    "注意    : --warn / --csv / --json / --no-color / --check 必须写在 -- 之后；写在前面程序会收到字面量 --，报「未知选项: --」",
  )
  println("")
  println("退出码: 0 正常 / 1 预警 / 2 超支 / 3 输入有误")
  println("")
  println("示例:")
  println(
    "  moon run cmd/main -- \"2026-12-05,合同模板,doubao-seed-2.1-lite,1200,800\" \"doubao-seed-2.1-lite,800,2700\" 10000 --warn 80",
  )
}

///|
fn parse_budget_text(text : String) -> Int64 raise {
  let limit : Int64 = @string.parse_int64(text) catch {
    _ =>
      raise Failure(
        "预算必须是整数微元（1 元 = 1000000 微元）: " + text,
      )
  }
  if limit < 0L {
    raise Failure("预算不能为负数: " + text)
  }
  limit
}

///|
/// 按参数计算一次报表。后续的文本、CSV、JSON 输出都只读取这份结果。
fn compute_report(
  usage_arg : String,
  price_arg : String,
  budget_arg : String?,
  warn_percent : Int32,
) -> ReportData raise {
  let usage_lines = split_records(usage_arg)
  let price_lines = split_records(price_arg)
  if usage_lines.length() == 0 {
    raise Failure("没有用量记录")
  }
  if price_lines.length() == 0 {
    raise Failure("没有单价记录")
  }
  let prices : Array[@lib.Price] = []
  for line in price_lines {
    prices.push(@lib.parse_price_line(line))
  }
  let by_project : Array[(String, Int64)] = []
  let by_model : Array[(String, Int64)] = []
  let mut total : Int64 = 0
  for line in usage_lines {
    let u = @lib.parse_usage_line(line)
    let p = @lib.find_price(prices, u.model)
    let c = @lib.cost_micro(u, p)
    total = add_total(total, c)
    by_project.push((u.project, c))
    by_model.push((u.model, c))
  }
  let mut code = 0
  let budget : BudgetInfo? = match budget_arg {
    Some(text) => {
      let limit = parse_budget_text(text)
      let v = @lib.verdict_with_warn(total, limit, warn_percent)
      code = if v.over { 2 } else if v.warn { 1 } else { 0 }
      let verdict = if v.over {
        "over"
      } else if v.warn {
        "warn"
      } else {
        "normal"
      }
      let used = if v.limit_micro == 0L {
        None
      } else {
        Some(@lib.fmt_percent(v.spent_micro, v.limit_micro))
      }
      Some(BudgetInfo::{
        limit_micro: limit,
        verdict,
        warn_percent,
        used_percent: used,
        over: v.over,
        warn: v.warn,
      })
    }
    None => None
  }
  ReportData::{
    records: usage_lines.length(),
    total_micro: total,
    by_project: @lib.group_sum(by_project),
    by_model: @lib.group_sum(by_model),
    budget,
    code,
  }
}

///|
fn render_report_text(
  data : ReportData,
  with_csv : Bool,
  color : Bool,
) -> String {
  let mut out = "usagecost 报表\n"
  out = out + "记录数: " + data.records.to_string() + "\n"
  out = out +
    "总花费: " +
    @lib.fmt_micro(data.total_micro) +
    " 元 (" +
    data.total_micro.to_string() +
    " 微元)\n"
  out = out + "\n"
  out = out + @lib.render_rows("按项目", data.by_project)
  out = out + "\n"
  out = out + @lib.render_rows("按模型", data.by_model)
  match data.budget {
    Some(v) => {
      out = out + "\n"
      out = out + "预算: " + @lib.fmt_micro(v.limit_micro) + " 元 -> "
      out = out +
        (if v.over { "超支" } else if v.warn { "预警" } else { "正常" })
      if v.limit_micro == 0L {
        out = out + " (预算为 0，不计占比)"
      } else if v.warn_percent > 0 {
        out = out +
          " (已用 " +
          @lib.fmt_percent(data.total_micro, v.limit_micro) +
          "，预警线 "
        out = out + v.warn_percent.to_string() + "%)"
      }
      out = out + "\n"
      if v.over || v.warn {
        out = out + "\n"
        out = out +
          banner(v.limit_micro, data.total_micro, v.warn_percent, v.warn, color)
      }
    }
    None => ()
  }
  if with_csv {
    out = out + "\n"
    out = out + @lib.render_csv(data.by_project)
  }
  out
}

///|
/// 转义 JSON 字符串里的引号、反斜杠和控制字符；中文等非 ASCII 字符原样保留。
fn json_escape(text : String) -> String {
  let hex = [
    "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "a", "b", "c", "d", "e", "f",
  ]
  let out = StringBuilder::StringBuilder()
  for ch in text {
    let code = ch.to_int()
    if ch == '"' {
      out.write_string("\\\"")
    } else if ch == '\\' {
      out.write_string("\\\\")
    } else if code == 8 {
      out.write_string("\\b")
    } else if code == 9 {
      out.write_string("\\t")
    } else if code == 10 {
      out.write_string("\\n")
    } else if code == 12 {
      out.write_string("\\f")
    } else if code == 13 {
      out.write_string("\\r")
    } else if code < 32 {
      out.write_string("\\u00")
      out.write_string(hex[code / 16])
      out.write_string(hex[code % 16])
    } else {
      out.write_char(ch)
    }
  }
  out.to_string()
}

///|
fn json_string(text : String) -> String {
  "\"" + json_escape(text) + "\""
}

///|
fn render_json_rows(rows : Array[(String, Int64)]) -> String {
  let mut out = "["
  let mut first = true
  for row in rows {
    if !first {
      out = out + ","
    }
    first = false
    out = out +
      "{\"key\":" +
      json_string(row.0) +
      ",\"amount_micro\":" +
      row.1.to_string() +
      ",\"amount_yuan\":\"" +
      @lib.fmt_micro(row.1) +
      "\"}"
  }
  out + "]"
}

///|
/// 单行 JSON：金额同时给整数微元与固定六位小数的十进制字符串，
/// 不把人民币金额放进可能丢精度的 JSON 浮点数。
fn render_report_json(data : ReportData) -> String {
  let mut out = "{\"schema_version\":1,\"mode\":\"report\",\"records\":" +
    data.records.to_string() +
    ",\"total_micro\":" +
    data.total_micro.to_string() +
    ",\"total_yuan\":\"" +
    @lib.fmt_micro(data.total_micro) +
    "\",\"by_project\":" +
    render_json_rows(data.by_project) +
    ",\"by_model\":" +
    render_json_rows(data.by_model) +
    ",\"budget\":"
  match data.budget {
    None => out = out + "null"
    Some(b) => {
      out = out +
        "{\"limit_micro\":" +
        b.limit_micro.to_string() +
        ",\"limit_yuan\":\"" +
        @lib.fmt_micro(b.limit_micro) +
        "\",\"verdict\":\"" +
        b.verdict +
        "\",\"warn_percent\":" +
        b.warn_percent.to_string() +
        ",\"used_percent\":"
      match b.used_percent {
        Some(used) => out = out + json_string(used)
        None => out = out + "null"
      }
      out = out + "}"
    }
  }
  out + "}"
}

///|
/// 按参数算出一份文本报表。所有输入都来自命令行参数，不读文件、不联网。
fn build_report(
  usage_arg : String,
  price_arg : String,
  budget_arg : String?,
  warn_percent : Int32,
  with_csv : Bool,
  color : Bool,
) -> Report raise {
  let data = compute_report(usage_arg, price_arg, budget_arg, warn_percent)
  Report::{ text: render_report_text(data, with_csv, color), code: data.code, }
}

///|
fn build_report_json(
  usage_arg : String,
  price_arg : String,
  budget_arg : String?,
  warn_percent : Int32,
) -> Report raise {
  let data = compute_report(usage_arg, price_arg, budget_arg, warn_percent)
  Report::{ text: render_report_json(data), code: data.code, }
}

///|
fn error_report(msg : String, json : Bool) -> Report {
  let safe = @lib.sanitize_terminal(msg)
  let text = if json {
    "{\"schema_version\":1,\"error\":" + json_string(safe) + "}"
  } else {
    "错误: " + safe + "\n"
  }
  Report::{ text, code: 3, }
}

///|
/// 把异常转成可读文本；JSON 模式下错误也是单行 JSON，退出码仍为 3。
fn report_or_error_mode(
  usage_arg : String,
  price_arg : String,
  budget_arg : String?,
  warn_percent : Int32,
  with_csv : Bool,
  color : Bool,
  json : Bool,
) -> Report {
  if json {
    build_report_json(usage_arg, price_arg, budget_arg, warn_percent) catch {
      Failure(msg) => error_report(msg, true)
      _ => error_report("无法解析输入", true)
    }
  } else {
    build_report(
      usage_arg, price_arg, budget_arg, warn_percent, with_csv, color,
    ) catch {
      Failure(msg) => error_report(msg, false)
      _ => error_report("无法解析输入", false)
    }
  }
}

///|
fn report_or_error(
  usage_arg : String,
  price_arg : String,
  budget_arg : String?,
  warn_percent : Int32,
  with_csv : Bool,
  color : Bool,
) -> Report {
  report_or_error_mode(
    usage_arg, price_arg, budget_arg, warn_percent, with_csv, color, false,
  )
}

///|
/// 调用前预算检查：每条记录都按上限价估算（cost_micro_upper）。
/// 已发生用量照常传真实 token；本次待发起的调用追加一条，input_tokens 填
/// tokenizer 数出的输入 token，output_tokens 填 API 的 max_tokens 上限。
/// 返回 0 放行 / 2 拦停 / 3 输入有误；预警只提示，不拦。
fn compute_check(
  usage_arg : String,
  price_arg : String,
  budget_arg : String?,
  warn_percent : Int32,
) -> CheckData raise {
  let budget_text = match budget_arg {
    Some(text) => text
    None =>
      raise Failure(
        "--check 必须提供预算微元（1 元 = 1000000 微元）",
      )
  }
  let usage_lines = split_records(usage_arg)
  let price_lines = split_records(price_arg)
  if usage_lines.length() == 0 {
    raise Failure("没有用量记录")
  }
  if price_lines.length() == 0 {
    raise Failure("没有单价记录")
  }
  let limit = parse_budget_text(budget_text)
  let prices : Array[@lib.Price] = []
  for line in price_lines {
    prices.push(@lib.parse_price_line(line))
  }
  let mut total : Int64 = 0
  for line in usage_lines {
    let u = @lib.parse_usage_line(line)
    let p = @lib.find_price(prices, u.model)
    total = add_total(total, @lib.cost_micro_upper(u, p))
  }
  let over = total > limit
  let warning = !over &&
    warn_percent > 0 &&
    limit > 0L &&
    @lib.verdict_with_warn(total, limit, warn_percent).warn
  CheckData::{
    records: usage_lines.length(),
    worst_micro: total,
    limit_micro: limit,
    over,
    warning,
  }
}

///|
fn render_check_text(data : CheckData, warn_percent : Int32) -> String {
  let mut out = "usagecost 调用前预算检查\n"
  out = out + "记录数: " + data.records.to_string() + "\n"
  out = out +
    "最坏花费: " +
    @lib.fmt_micro(data.worst_micro) +
    " 元 (" +
    data.worst_micro.to_string() +
    " 微元)\n"
  out = out + "预算: " + @lib.fmt_micro(data.limit_micro) + " 元\n"
  if data.over {
    out = out +
      "结论: 拦停，最坏花费超出预算 " +
      @lib.fmt_micro(data.worst_micro - data.limit_micro) +
      " 元，不要发起调用\n"
  } else {
    out = out +
      "结论: 放行，距预算还剩 " +
      @lib.fmt_micro(data.limit_micro - data.worst_micro) +
      " 元\n"
  }
  if data.warning {
    out = out +
      "提示: 最坏花费已达预警线 " +
      warn_percent.to_string() +
      "%（仍放行）\n"
  }
  out
}

///|
fn render_check_json(data : CheckData, warn_percent : Int32) -> String {
  let delta = data.limit_micro - data.worst_micro
  let decision = if data.over { "block" } else { "allow" }
  "{\"schema_version\":1,\"mode\":\"check\",\"records\":" +
  data.records.to_string() +
  ",\"worst_micro\":" +
  data.worst_micro.to_string() +
  ",\"worst_yuan\":\"" +
  @lib.fmt_micro(data.worst_micro) +
  "\",\"limit_micro\":" +
  data.limit_micro.to_string() +
  ",\"limit_yuan\":\"" +
  @lib.fmt_micro(data.limit_micro) +
  "\",\"decision\":\"" +
  decision +
  "\",\"delta_micro\":" +
  delta.to_string() +
  ",\"delta_yuan\":\"" +
  @lib.fmt_micro(delta) +
  "\",\"warn_percent\":" +
  warn_percent.to_string() +
  ",\"warning\":" +
  (if data.warning { "true" } else { "false" }) +
  "}"
}

///|
fn build_check(
  usage_arg : String,
  price_arg : String,
  budget_arg : String?,
  warn_percent : Int32,
) -> Report raise {
  let data = compute_check(usage_arg, price_arg, budget_arg, warn_percent)
  Report::{
    text: render_check_text(data, warn_percent),
    code: if data.over {
      2
    } else {
      0
    },
  }
}

///|
fn build_check_json(
  usage_arg : String,
  price_arg : String,
  budget_arg : String?,
  warn_percent : Int32,
) -> Report raise {
  let data = compute_check(usage_arg, price_arg, budget_arg, warn_percent)
  Report::{
    text: render_check_json(data, warn_percent),
    code: if data.over {
      2
    } else {
      0
    },
  }
}

///|
fn check_or_error(
  usage_arg : String,
  price_arg : String,
  budget_arg : String?,
  warn_percent : Int32,
) -> Report {
  check_or_error_mode(usage_arg, price_arg, budget_arg, warn_percent, false)
}

///|
fn check_or_error_mode(
  usage_arg : String,
  price_arg : String,
  budget_arg : String?,
  warn_percent : Int32,
  json : Bool,
) -> Report {
  if json {
    build_check_json(usage_arg, price_arg, budget_arg, warn_percent) catch {
      Failure(msg) => error_report(msg, true)
      _ => error_report("无法解析输入", true)
    }
  } else {
    build_check(usage_arg, price_arg, budget_arg, warn_percent) catch {
      Failure(msg) => error_report(msg, false)
      _ => error_report("无法解析输入", false)
    }
  }
}

///|
/// 版本号与仓库地址。`moon.mod` 里也有一份版本号，改版本时两处一起改。
let version : String = "0.1.5"

///|
let repo_url : String = "https://github.com/3443476766/usagecost"

///|
/// 命令行解析结果。把「读参数」和「算报表」拆开，前者可以单独测。
struct Config {
  positional : Array[String]
  warn_percent : Int32
  with_csv : Bool
  json : Bool
  color : Bool
  show_version : Bool
  check : Bool
}

///|
/// 解析命令行。选项名写错、`--warn` 后面的值不是整数时给出可读报错，
/// 而不是把它当成位置参数，最后变成看不懂的 `invalid syntax`。
fn parse_args(args : Array[String]) -> Config raise {
  let positional : Array[String] = []
  let mut with_csv = false
  let mut json = false
  let mut color = true
  let mut show_version = false
  let mut check = false
  let mut warn_percent = 0
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--csv" {
      with_csv = true
      i = i + 1
    } else if a == "--json" {
      json = true
      i = i + 1
    } else if a == "--no-color" {
      color = false
      i = i + 1
    } else if a == "--version" {
      show_version = true
      i = i + 1
    } else if a == "--check" {
      check = true
      i = i + 1
    } else if a == "--warn" {
      if i + 1 >= args.length() {
        raise Failure(
          "选项 --warn 需要跟一个 0-100 的整数，例如 --warn 80",
        )
      }
      let raw : Int32? = Some(@string.parse_int(args[i + 1]).to_int()) catch {
        _ => None
      }
      match raw {
        Some(n) => {
          if n < 0 || n > 100 {
            raise Failure("预警线必须是 0-100 的整数: " + args[i + 1])
          }
          warn_percent = n
        }
        None =>
          raise Failure("预警线必须是 0-100 的整数: " + args[i + 1])
      }
      i = i + 2
    } else if a.has_prefix("--") {
      raise Failure(
        "未知选项: " +
        a +
        "（可用: --warn 百分比 / --csv / --json / --no-color / --version / --check）",
      )
    } else {
      positional.push(a)
      i = i + 1
    }
  }
  if !show_version && check && with_csv {
    raise Failure(
      "--check 不支持与 --csv 同时使用；请分开执行检查与导出",
    )
  }
  if !show_version && with_csv && json {
    raise Failure(
      "--json 不支持与 --csv 同时使用；请分开选择输出格式",
    )
  }
  if positional.length() > 3 {
    let mut extra = ""
    for j = 3; j < positional.length(); j = j + 1 {
      if j > 3 {
        extra = extra + " "
      }
      extra = extra + positional[j]
    }
    raise Failure(
      "位置参数过多（最多 3 个：用量记录、单价表、预算微元），多余: " +
      extra,
    )
  }
  Config::{
    positional,
    warn_percent,
    with_csv,
    json,
    color,
    show_version,
    check,
  }
}

///|
/// 按配置产出退出码：打印结果或用法，返回 0/1/2/3。
fn run(cfg : Config) -> Int32 {
  if cfg.show_version {
    println("usagecost " + version)
    println(repo_url)
    0
  } else if cfg.check {
    if cfg.positional.length() < 2 {
      let report = error_report(
        "--check 需要 <用量记录> <单价表> <预算微元>",
        cfg.json,
      )
      println(report.text)
      3
    } else {
      let budget = if cfg.positional.length() >= 3 {
        Some(cfg.positional[2])
      } else {
        None
      }
      let report = if cfg.json {
        check_or_error_mode(
          cfg.positional[0],
          cfg.positional[1],
          budget,
          cfg.warn_percent,
          true,
        )
      } else {
        check_or_error(
          cfg.positional[0],
          cfg.positional[1],
          budget,
          cfg.warn_percent,
        )
      }
      println(report.text)
      report.code
    }
  } else if cfg.positional.length() == 0 {
    if cfg.json {
      let report = error_report(
        "需要 <用量记录> <单价表> [预算微元]", true,
      )
      println(report.text)
      3
    } else {
      print_usage()
      0
    }
  } else if cfg.positional.length() == 1 {
    let report = error_report(
      "需要 <用量记录> <单价表> [预算微元]",
      cfg.json,
    )
    println(report.text)
    3
  } else {
    let budget = if cfg.positional.length() >= 3 {
      Some(cfg.positional[2])
    } else {
      None
    }
    let report = if cfg.json {
      report_or_error_mode(
        cfg.positional[0],
        cfg.positional[1],
        budget,
        cfg.warn_percent,
        true,
        true,
        true,
      )
    } else {
      report_or_error(
        cfg.positional[0],
        cfg.positional[1],
        budget,
        cfg.warn_percent,
        cfg.with_csv,
        cfg.color,
      )
    }
    println(report.text)
    report.code
  }
}

///|
fn wants_json_flag(args : Array[String]) -> Bool {
  let mut wanted = false
  for i = 1; i < args.length(); i = i + 1 {
    if args[i] == "--json" {
      wanted = true
    }
  }
  wanted
}

///|
fn main {
  let args = @env.args()
  let json_mode = wants_json_flag(args)
  let parsed : Config? = Some(parse_args(args)) catch {
    Failure(msg) => {
      if json_mode {
        println(error_report(msg, true).text)
      } else {
        println("错误: " + @lib.sanitize_terminal(msg))
        println("")
        print_usage()
      }
      None
    }
    _ => {
      if json_mode {
        println(error_report("无法解析输入", true).text)
      }
      None
    }
  }
  match parsed {
    None => @env.exit(3)
    Some(cfg) => @env.exit(run(cfg))
  }
}
