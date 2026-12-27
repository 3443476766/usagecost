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
