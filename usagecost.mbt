// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 3443476766

///|
/// 一条用量记录：某天、某个项目、某个模型的一次调用消耗了多少 token。
/// 数据来源是本地日志，本项目不做任何采集。
pub(all) struct Usage {
  date : String
  project : String
  model : String
  input_tokens : Int64
  output_tokens : Int64
}

///|
/// 一个模型的单价，单位是「微元 / 千 token」。
/// 1 元 = 1_000_000 微元，所以 0.15 元/百万 token 记为 150。
/// 全程整数运算，不使用浮点数，避免累加误差导致对账不一致。
pub(all) struct Price {
  model : String
  input_micro_per_ktoken : Int64
  output_micro_per_ktoken : Int64
}

///|
/// 预算判定结果。
/// 三态：正常 / 预警 / 超支。warn_micro 为 0 表示未启用预警。
pub(all) struct Verdict {
  spent_micro : Int64
  limit_micro : Int64
  warn_micro : Int64
  over : Bool
  warn : Bool
}

///|
/// 切分字段。除半角逗号外，也接受全角逗号，并忽略字段两侧空白，
/// 避免手工粘贴时因为输入法状态导致整行解析失败。
fn split_fields(line : String) -> Array[String] {
  let out : Array[String] = []
  for part in line.split("，") {
    for field in part.split(",") {
      out.push(field.trim().to_owned())
    }
  }
  out
}

///|
/// 数值字段的最大值。超过上限直接报错，避免后续乘法在 Int64 内也溢出。
let max_tokens : Int64 = 1000000000L

///|
let max_price : Int64 = 1000000L

///|
/// 不允许直接进入终端、CSV 或错误信息的字符：C0/C1 控制字符、
/// 双向文本控制符、行分隔符和 BOM。它们没有业务含义，却可以改写终端显示。
fn is_unsafe_char(ch : Char) -> Bool {
  if ch.is_control() {
    return true
  }
  let code = ch.to_int()
  code == 0x2028 ||
  code == 0x2029 ||
  code == 0x200E ||
  code == 0x200F ||
  code == 0x061C ||
  code == 0xFEFF ||
  (code >= 0x202A && code <= 0x202E) ||
  (code >= 0x2066 && code <= 0x2069)
}

///|
/// 把不可信文本里的危险字符替换成 `?`，保留正常文字，供终端输出前使用。
/// 这是显示层兜底，不是数据清洗；原始输入校验见 `validate_label`。
pub fn sanitize_terminal(text : String) -> String {
  let out = StringBuilder::StringBuilder()
  for ch in text {
    out.write_char(if is_unsafe_char(ch) { '?' } else { ch })
  }
  out.to_string()
}

///|
/// 日期、项目名、模型名等标签必须非空，且不能含控制字符或双向文本控制符。
fn validate_label(field : String, label : String) -> Unit raise {
  if field == "" {
    raise Failure(label + " 不能为空")
  }
  for ch in field {
    if is_unsafe_char(ch) {
      raise Failure(
        label + " 含不支持的控制字符或双向文本控制符",
      )
    }
  }
}

///|
/// 解析一个非负整数字段：要求是整数、不能为负、不能超过上限。
fn parse_nonneg_int(field : String, label : String, max : Int64) -> Int64 raise {
  let n : Int64 = @string.parse_int64(field) catch {
    _ => raise Failure(label + " 必须是整数: " + sanitize_terminal(field))
  }
  if n < 0L {
    raise Failure(label + " 不能为负数: " + sanitize_terminal(field))
  }
  if n > max {
    raise Failure(
      label +
      " 超出支持范围（上限 " +
      max.to_string() +
      "）: " +
      sanitize_terminal(field),
    )
  }
  n
}

///|
/// 解析一行用量记录，格式为 `date,project,model,input_tokens,output_tokens`。
pub fn parse_usage_line(line : String) -> Usage raise {
  let f = split_fields(line)
  if f.length() != 5 {
    raise Failure(
      "usage line needs 5 fields (date,project,model,input_tokens,output_tokens), got " +
      f.length().to_string() +
      ": " +
      sanitize_terminal(line),
    )
  }
  validate_label(f[0], "日期")
  validate_label(f[1], "项目名")
  validate_label(f[2], "模型名")
  Usage::{
    date: f[0],
    project: f[1],
    model: f[2],
    input_tokens: parse_nonneg_int(f[3], "输入 token 数", max_tokens),
    output_tokens: parse_nonneg_int(f[4], "输出 token 数", max_tokens),
  }
}

///|
/// 解析一行价格，格式为 `model,input_micro_per_ktoken,output_micro_per_ktoken`。
pub fn parse_price_line(line : String) -> Price raise {
  let f = split_fields(line)
  if f.length() != 3 {
    raise Failure(
      "price line needs 3 fields (model,input_micro_per_ktoken,output_micro_per_ktoken), got " +
      f.length().to_string() +
      ": " +
      sanitize_terminal(line),
    )
  }
  validate_label(f[0], "模型名")
  Price::{
    model: f[0],
    input_micro_per_ktoken: parse_nonneg_int(f[1], "输入单价", max_price),
    output_micro_per_ktoken: parse_nonneg_int(f[2], "输出单价", max_price),
  }
}

///|
/// 按模型名查单价，查不到就明确报错，不做静默兜底。
/// 同一模型出现多条价格时同样报错：静默采用第一条可能低估成本、误放行调用。
pub fn find_price(prices : Array[Price], model : String) -> Price raise {
  let mut found : Price? = None
  for p in prices {
    if p.model == model {
      match found {
        Some(_) =>
          raise Failure("模型有重复报价: " + sanitize_terminal(model))
        None => found = Some(p)
      }
    }
  }
  match found {
    Some(p) => p
    None => raise Failure("unknown model: " + sanitize_terminal(model))
  }
}

///|
/// 单笔花费，单位为微元。
/// 计算式：token 数 * 微元/千token / 1000，整数除法向下取整。
/// 全程 Int64：输出单价 2700 微元/千 token、795,365 token 时乘积
/// 2,147,485,500 仍在 Int64 内，不会再像 Int32 那样溢出翻负。
pub fn cost_micro(u : Usage, p : Price) -> Int64 {
  let input_cost = u.input_tokens * p.input_micro_per_ktoken / 1000L
  let output_cost = u.output_tokens * p.output_micro_per_ktoken / 1000L
  input_cost + output_cost
}

///|
/// 调用前上限估算：输入、输出各自「向上取整」一次，结果不低于精确值。
/// 用于 `--check`：把 output_tokens 位置填成本次调用的 max_tokens 上限，
/// 已发生用量按 cost_micro 向下取整记账，二者合计不超过预算时，实际花费必然不超预算。
pub fn cost_micro_upper(u : Usage, p : Price) -> Int64 {
  let input_cost = (u.input_tokens * p.input_micro_per_ktoken + 999L) / 1000L
  let output_cost = (u.output_tokens * p.output_micro_per_ktoken + 999L) / 1000L
  input_cost + output_cost
}

///|
/// 求和。
pub fn total_micro(values : Array[Int64]) -> Int64 {
  let mut sum : Int64 = 0
  for v in values {
    sum = sum + v
  }
  sum
}

///|
/// 按 key 归集求和，保持首次出现的顺序。
pub fn group_sum(pairs : Array[(String, Int64)]) -> Array[(String, Int64)] {
  let out : Array[(String, Int64)] = []
  for pair in pairs {
    let key = pair.0
    let value = pair.1
    let mut at = -1
    for i = 0; i < out.length(); i = i + 1 {
      if out[i].0 == key {
        at = i
      }
    }
    if at >= 0 {
      out[at] = (key, out[at].1 + value)
    } else {
      out.push((key, value))
    }
  }
  out
}

///|
/// 预算判定（不启用预警，等价于旧行为）。
pub fn verdict(spent : Int64, limit : Int64) -> Verdict {
  verdict_with_warn(spent, limit, 0)
}

///|
/// 带预警阈值的预算判定。
/// `warn_percent` 是「占预算的百分比」，例如 80 表示用到 80% 就开始预警；
/// 传 0 表示不启用。判定优先级：超支 > 预警 > 正常，正好等于预算不算超支。
pub fn verdict_with_warn(
  spent : Int64,
  limit : Int64,
  warn_percent : Int32,
) -> Verdict {
  let pct = if warn_percent < 0 {
    0
  } else if warn_percent > 100 {
    100
  } else {
    warn_percent
  }
  // 预警线 = limit * pct / 100。先除后乘，避免大预算时 Int64 溢出。
  let p = pct.to_int64()
  let warn_micro = if pct > 0 {
    limit / 100L * p + limit % 100L * p / 100L
  } else {
    0L
  }
  let over = spent > limit
  let warn = if over {
    false
  } else if warn_micro <= 0L {
    false
  } else {
    spent >= warn_micro
  }
  Verdict::{ spent_micro: spent, limit_micro: limit, warn_micro, over, warn, }
}

///|
/// 已用比例，保留一位小数，向下截断（不四舍五入，避免把没花到的钱说成花到了）。
/// 整个算式留在 Int64：金额很大而预算很小时，千分比会超过 Int32 上限
/// （例如 2,268,000 微元 / 1 微元 = 2,268,000,000 千分比），
/// 若中途转回 Int32 会翻负，打印出「已用 -202696729.-6%」这样的乱码。
pub fn fmt_percent(spent : Int64, limit : Int64) -> String {
  if limit <= 0L {
    "0.0%"
  } else {
    let permille = spent * 1000L / limit
    let neg = permille < 0L
    let abs_permille = if neg { -permille } else { permille }
    let body = (abs_permille / 10L).to_string() +
      "." +
      (abs_permille % 10L).to_string() +
      "%"
    if neg {
      "-" + body
    } else {
      body
    }
  }
}

///|
fn pad6(n : Int64) -> String {
  if n < 10L {
    "00000" + n.to_string()
  } else if n < 100L {
    "0000" + n.to_string()
  } else if n < 1000L {
    "000" + n.to_string()
  } else if n < 10000L {
    "00" + n.to_string()
  } else if n < 100000L {
    "0" + n.to_string()
  } else {
    n.to_string()
  }
}

///|
/// 把微元格式化成「元」，固定 6 位小数，便于逐字比对输出。
pub fn fmt_micro(micro : Int64) -> String {
  let sign = if micro < 0L { "-" } else { "" }
  let abs = if micro < 0L { -micro } else { micro }
  let yuan = abs / 1000000L
  let frac = abs % 1000000L
  sign + yuan.to_string() + "." + pad6(frac)
}

///|
/// 渲染一段可读报表。
pub fn render_rows(title : String, rows : Array[(String, Int64)]) -> String {
  let mut out = title + "\n"
  for row in rows {
    out = out +
      "  " +
      sanitize_terminal(row.0) +
      "  " +
      fmt_micro(row.1) +
      " 元\n"
  }
  out
}

///|
/// 按 RFC 4180 转义一个 CSV 文本字段：
/// 含逗号、双引号、换行的字段用双引号包起来，内部双引号成对；
/// 首个非空白/非控制字符是 `=` `+` `-` `@` 的文本会被表格软件当成公式，
/// 或开头是 ASCII 控制符/空白时，前面补一个单引号，
/// 防止打开 CSV 时触发公式注入（项目名可以以这些字符开头，例如 `=1+1`）。
fn csv_escape(field : String) -> String {
  let mut first = '\u{0}'
  for ch in field {
    if !ch.is_control() && !ch.is_whitespace() {
      first = ch
      break
    }
  }
  let risky = first == '=' ||
    first == '+' ||
    first == '-' ||
    first == '@' ||
    field.has_prefix("\t") ||
    field.has_prefix("\r") ||
    field.has_prefix("\n")
  let body = if risky { "'" + field } else { field }
  let needs_quote = body.contains(",") ||
    body.contains("\"") ||
    body.contains("\n") ||
    body.contains("\r")
  if needs_quote {
    let mut joined = ""
    let mut first = true
    for part in body.split("\"") {
      if !first {
        joined = joined + "\"\""
      }
      joined = joined + part.to_owned()
      first = false
    }
    "\"" + joined + "\""
  } else {
    body
  }
}

///|
/// 渲染 CSV，供表格工具二次处理。
/// 文本列按 RFC 4180 转义并防公式注入；数值列由整数格式化得到，不含用户内容。
pub fn render_csv(rows : Array[(String, Int64)]) -> String {
  let mut out = "key,amount_micro,amount_yuan\n"
  for row in rows {
    out = out +
      csv_escape(row.0) +
      "," +
      row.1.to_string() +
      "," +
      fmt_micro(row.1) +
      "\n"
  }
  out
}
