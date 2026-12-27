// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 3443476766

// WASM bridge: reuses the report kernel, exposes a tiny numeric ABI to web/app.js.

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
priv struct Report {
  text : String
  code : Int32
}

///|
/// 报表的结构化结果。文本、CSV 与 JSON 都从同一份计算结果渲染，
/// 避免不同输出格式各自计费一遍而产生口径漂移。
priv struct ReportData {
  records : Int32
  total_micro : Int64
  by_project : Array[(String, Int64)]
  by_model : Array[(String, Int64)]
  budget : BudgetInfo?
  code : Int32
}

///|
priv struct BudgetInfo {
  limit_micro : Int64
  verdict : String
  warn_percent : Int32
  used_percent : String?
}

///|
priv struct CheckData {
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
let input_usage : StringBuilder = StringBuilder()

///|
let input_price : StringBuilder = StringBuilder()

///|
let input_budget : StringBuilder = StringBuilder()

///|
let output_bytes : Ref[Bytes] = Ref(b"")

///|
fn input_for(field : Int32) -> StringBuilder? {
  if field == 0 {
    Some(input_usage)
  } else if field == 1 {
    Some(input_price)
  } else if field == 2 {
    Some(input_budget)
  } else {
    None
  }
}

///|
fn web_report_json(
  usage_arg : String,
  price_arg : String,
  budget_arg : String?,
  warn_percent : Int32,
) -> Report raise {
  let data = compute_report(usage_arg, price_arg, budget_arg, warn_percent)
  Report::{ text: render_report_json(data), code: data.code, }
}

///|
fn web_check_json(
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
/// Clear all input buffers and any previous result. Called once after instantiation.
#export_name("usagecost_reset")
pub fn reset() -> Unit {
  input_usage.reset()
  input_price.reset()
  input_budget.reset()
  output_bytes.val = b""
}

///|
/// Append one Unicode scalar to a field buffer: 0 = usage, 1 = price book, 2 = budget.
/// Non-scalar code units are ignored; JS iterates by code point (`for...of`).
#export_name("usagecost_push_char")
pub fn push_char(field : Int32, code_point : Int32) -> Unit {
  if code_point.to_char() is Some(ch) {
    if input_for(field) is Some(buffer) {
      buffer.write_char(ch)
    }
  }
}

///|
/// Evaluate the buffered inputs and return a CLI-compatible exit code
/// (0 normal / 1 warn / 2 over or blocked / 3 invalid input).
/// `check_mode` is 0 for a report and non-zero for pre-call worst-case check.
/// Output is always single-line JSON, readable through the byte getters below.
#export_name("usagecost_run")
pub fn run(warn_percent : Int32, check_mode : Int32) -> Int32 {
  let report = if warn_percent < 0 || warn_percent > 100 {
    error_report("预警百分比必须是 0 到 100 的整数", true)
  } else {
    let usage_arg = input_usage.to_string()
    let price_arg = input_price.to_string()
    let raw_budget = input_budget.to_string()
    let budget_arg : String? = if raw_budget.trim() == "" {
      None
    } else {
      Some(raw_budget)
    }
    if check_mode != 0 {
      web_check_json(usage_arg, price_arg, budget_arg, warn_percent) catch {
        Failure(msg) => error_report(msg, true)
        _ => error_report("无法解析输入", true)
      }
    } else {
      web_report_json(usage_arg, price_arg, budget_arg, warn_percent) catch {
        Failure(msg) => error_report(msg, true)
        _ => error_report("无法解析输入", true)
      }
    }
  }
  output_bytes.val = @utf8.encode(report.text)
  report.code
}

///|
#export_name("usagecost_get_len")
pub fn output_len() -> Int32 {
  output_bytes.val.length()
}

///|
#export_name("usagecost_get_byte")
pub fn output_byte(index : Int32) -> Int32 {
  if index >= 0 && index < output_bytes.val.length() {
    output_bytes.val[index].to_int()
  } else {
    0
  }
}
