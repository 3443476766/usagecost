// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 张廷康

///|
/// 一条用量记录：某天、某个项目、某个模型的一次调用消耗了多少 token。
/// 数据来源是本地日志，本项目不做任何采集。
pub(all) struct Usage {
  date : String
  project : String
  model : String
  input_tokens : Int32
  output_tokens : Int32
}

///|
/// 一个模型的单价，单位是「微元 / 千 token」。
/// 1 元 = 1_000_000 微元，所以 0.15 元/百万 token 记为 150。
/// 全程整数运算，不使用浮点数，避免累加误差导致对账不一致。
pub(all) struct Price {
  model : String
  input_micro_per_ktoken : Int32
  output_micro_per_ktoken : Int32
}

///|
/// 预算判定结果。
/// 三态：正常 / 预警 / 超支。warn_micro 为 0 表示未启用预警。
pub(all) struct Verdict {
  spent_micro : Int32
  limit_micro : Int32
  warn_micro : Int32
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
/// 解析一行用量记录，格式为 `date,project,model,input_tokens,output_tokens`。
pub fn parse_usage_line(line : String) -> Usage raise {
  let f = split_fields(line)
  if f.length() != 5 {
    raise Failure(
      "usage line needs 5 fields (date,project,model,input_tokens,output_tokens), got " +
      f.length().to_string() +
      ": " +
      line,
    )
  }
  Usage::{
    date: f[0],
    project: f[1],
    model: f[2],
    input_tokens: @string.parse_int(f[3]).to_int(),
    output_tokens: @string.parse_int(f[4]).to_int(),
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
      line,
    )
  }
  Price::{
    model: f[0],
    input_micro_per_ktoken: @string.parse_int(f[1]).to_int(),
    output_micro_per_ktoken: @string.parse_int(f[2]).to_int(),
  }
}

///|
/// 按模型名查单价，查不到就明确报错，不做静默兜底。
pub fn find_price(prices : Array[Price], model : String) -> Price raise {
  for p in prices {
    if p.model == model {
      return p
    }
  }
  raise Failure("unknown model: " + model)
}

///|
/// 单笔花费，单位为微元。
/// 计算式：token 数 * 微元/千token / 1000，整数除法向下取整。
pub fn cost_micro(u : Usage, p : Price) -> Int32 {
  let input_cost = u.input_tokens * p.input_micro_per_ktoken / 1000
  let output_cost = u.output_tokens * p.output_micro_per_ktoken / 1000
  input_cost + output_cost
}

///|
/// 求和。
pub fn total_micro(values : Array[Int32]) -> Int32 {
  let mut sum = 0
  for v in values {
    sum = sum + v
  }
  sum
}

///|
/// 按 key 归集求和，保持首次出现的顺序。
pub fn group_sum(pairs : Array[(String, Int32)]) -> Array[(String, Int32)] {
  let out : Array[(String, Int32)] = []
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
pub fn verdict(spent : Int32, limit : Int32) -> Verdict {
  verdict_with_warn(spent, limit, 0)
}

///|
/// 带预警阈值的预算判定。
/// `warn_percent` 是「占预算的百分比」，例如 80 表示用到 80% 就开始预警；
/// 传 0 表示不启用。判定优先级：超支 > 预警 > 正常，正好等于预算不算超支。
pub fn verdict_with_warn(
  spent : Int32,
  limit : Int32,
  warn_percent : Int32,
) -> Verdict {
  let pct = if warn_percent < 0 {
    0
  } else if warn_percent > 100 {
    100
  } else {
    warn_percent
  }
  // 预警线 = limit * pct / 100。先除后乘，避免大预算时 Int 溢出。
  let warn_micro = if pct > 0 {
    limit / 100 * pct + limit % 100 * pct / 100
  } else {
    0
  }
  let over = spent > limit
  let warn = if over {
    false
  } else if warn_micro <= 0 {
    false
  } else {
    spent >= warn_micro
  }
  Verdict::{ spent_micro: spent, limit_micro: limit, warn_micro, over, warn, }
}

///|
/// 已用比例，保留一位小数，向下截断（不四舍五入，避免把没花到的钱说成花到了）。
/// 整个算式留在 Int64：金额接近 Int32 上限而预算很小时，千分比会超过
/// Int32 上限（例如 2,268,000 微元 / 1 微元 = 2,268,000,000 千分比），
/// 若中途转回 Int32 会翻负，打印出「已用 -202696729.-6%」这样的乱码。
pub fn fmt_percent(spent : Int32, limit : Int32) -> String {
  if limit <= 0 {
    "0.0%"
  } else {
    let permille = spent.to_int64() * 1000L / limit.to_int64()
    let neg = permille < 0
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
fn pad6(n : Int32) -> String {
  if n < 10 {
    "00000" + n.to_string()
  } else if n < 100 {
    "0000" + n.to_string()
  } else if n < 1000 {
    "000" + n.to_string()
  } else if n < 10000 {
    "00" + n.to_string()
  } else if n < 100000 {
    "0" + n.to_string()
  } else {
    n.to_string()
  }
}

///|
/// 把微元格式化成「元」，固定 6 位小数，便于逐字比对输出。
pub fn fmt_micro(micro : Int32) -> String {
  let sign = if micro < 0 { "-" } else { "" }
  let abs = if micro < 0 { -micro } else { micro }
  let yuan = abs / 1000000
  let frac = abs % 1000000
  sign + yuan.to_string() + "." + pad6(frac)
}

///|
/// 渲染一段可读报表。
pub fn render_rows(title : String, rows : Array[(String, Int32)]) -> String {
  let mut out = title + "\n"
  for row in rows {
    out = out + "  " + row.0 + "  " + fmt_micro(row.1) + " 元\n"
  }
  out
}

///|
/// 渲染 CSV，供表格工具二次处理。
pub fn render_csv(rows : Array[(String, Int32)]) -> String {
  let mut out = "key,amount_micro,amount_yuan\n"
  for row in rows {
    out = out + row.0 + "," + row.1.to_string() + "," + fmt_micro(row.1) + "\n"
  }
  out
}
