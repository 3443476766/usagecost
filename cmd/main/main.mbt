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
    "  moon run cmd/main -- <用量记录> <单价表> [预算微元] [--warn 百分比] [--csv] [--no-color] [--check]",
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
    "注意    : --warn / --csv / --no-color / --check 必须写在 -- 之后；写在前面程序会收到字面量 --，报「未知选项: --」",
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
/// 按参数算出一份报表。所有输入都来自命令行参数，不读文件、不联网。
fn build_report(
  usage_arg : String,
  price_arg : String,
  budget_arg : String?,
  warn_percent : Int32,
  with_csv : Bool,
  color : Bool,
) -> Report raise {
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
  let mut out = "usagecost 报表\n"
  out = out + "记录数: " + usage_lines.length().to_string() + "\n"
  out = out +
    "总花费: " +
    @lib.fmt_micro(total) +
    " 元 (" +
    total.to_string() +
    " 微元)\n"
  out = out + "\n"
  out = out + @lib.render_rows("按项目", @lib.group_sum(by_project))
  out = out + "\n"
  out = out + @lib.render_rows("按模型", @lib.group_sum(by_model))
  let mut code = 0
  match budget_arg {
    Some(text) => {
      let limit : Int64 = @string.parse_int64(text) catch {
        _ =>
          raise Failure(
            "预算必须是整数微元（1 元 = 1000000 微元）: " + text,
          )
      }
      if limit < 0L {
        raise Failure("预算不能为负数: " + text)
      }
      let v = @lib.verdict_with_warn(total, limit, warn_percent)
      out = out + "\n"
      out = out + "预算: " + @lib.fmt_micro(v.limit_micro) + " 元 -> "
      out = out +
        (if v.over { "超支" } else if v.warn { "预警" } else { "正常" })
      if v.limit_micro == 0L {
        out = out + " (预算为 0，不计占比)"
      } else if warn_percent > 0 {
        out = out +
          " (已用 " +
          @lib.fmt_percent(v.spent_micro, v.limit_micro) +
          "，预警线 "
        out = out + warn_percent.to_string() + "%)"
      }
      out = out + "\n"
      if v.over || v.warn {
        out = out + "\n"
        out = out +
          banner(v.limit_micro, v.spent_micro, warn_percent, v.warn, color)
      }
      code = if v.over { 2 } else if v.warn { 1 } else { 0 }
    }
    None => ()
  }
  if with_csv {
    out = out + "\n"
    out = out + @lib.render_csv(@lib.group_sum(by_project))
  }
  Report::{ text: out, code, }
}

///|
/// 把异常转成可读文本，保证命令行任何输入都有输出、不会崩。
fn report_or_error(
  usage_arg : String,
  price_arg : String,
  budget_arg : String?,
  warn_percent : Int32,
  with_csv : Bool,
  color : Bool,
) -> Report {
  build_report(usage_arg, price_arg, budget_arg, warn_percent, with_csv, color) catch {
    Failure(msg) =>
      Report::{
        text: "错误: " + @lib.sanitize_terminal(msg) + "\n",
        code: 3,
      }
    _ => Report::{ text: "错误: 无法解析输入\n", code: 3, }
  }
}

///|
/// 调用前预算检查：每条记录都按上限价估算（cost_micro_upper）。
/// 已发生用量照常传真实 token；本次待发起的调用追加一条，input_tokens 填
/// tokenizer 数出的输入 token，output_tokens 填 API 的 max_tokens 上限。
/// 返回 0 放行 / 2 拦停 / 3 输入有误；预警只提示，不拦。
fn build_check(
  usage_arg : String,
  price_arg : String,
  budget_arg : String?,
  warn_percent : Int32,
) -> Report raise {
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
  let limit : Int64 = @string.parse_int64(budget_text) catch {
    _ =>
      raise Failure(
        "预算必须是整数微元（1 元 = 1000000 微元）: " +
        budget_text,
      )
  }
  if limit < 0L {
    raise Failure("预算不能为负数: " + budget_text)
  }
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
  let mut out = "usagecost 调用前预算检查\n"
  out = out + "记录数: " + usage_lines.length().to_string() + "\n"
  out = out +
    "最坏花费: " +
    @lib.fmt_micro(total) +
    " 元 (" +
    total.to_string() +
    " 微元)\n"
  out = out + "预算: " + @lib.fmt_micro(limit) + " 元\n"
  if over {
    out = out +
      "结论: 拦停，最坏花费超出预算 " +
      @lib.fmt_micro(total - limit) +
      " 元，不要发起调用\n"
  } else {
    out = out +
      "结论: 放行，距预算还剩 " +
      @lib.fmt_micro(limit - total) +
      " 元\n"
  }
  if !over && warn_percent > 0 && limit > 0L {
    let v = @lib.verdict_with_warn(total, limit, warn_percent)
    if v.warn {
      out = out +
        "提示: 最坏花费已达预警线 " +
        warn_percent.to_string() +
        "%（仍放行）\n"
    }
  }
  Report::{ text: out, code: if over { 2 } else { 0 }, }
}

///|
fn check_or_error(
  usage_arg : String,
  price_arg : String,
  budget_arg : String?,
  warn_percent : Int32,
) -> Report {
  build_check(usage_arg, price_arg, budget_arg, warn_percent) catch {
    Failure(msg) =>
      Report::{
        text: "错误: " + @lib.sanitize_terminal(msg) + "\n",
        code: 3,
      }
    _ => Report::{ text: "错误: 无法解析输入\n", code: 3, }
  }
}

///|
/// 版本号与仓库地址。`moon.mod` 里也有一份版本号，改版本时两处一起改。
let version : String = "0.1.4"

///|
let repo_url : String = "https://github.com/3443476766/usagecost"

///|
/// 命令行解析结果。把「读参数」和「算报表」拆开，前者可以单独测。
struct Config {
  positional : Array[String]
  warn_percent : Int32
  with_csv : Bool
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
        "（可用: --warn 百分比 / --csv / --no-color / --version / --check）",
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
  Config::{ positional, warn_percent, with_csv, color, show_version, check, }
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
      println(
        "错误: --check 需要 <用量记录> <单价表> <预算微元>",
      )
      3
    } else {
      let budget = if cfg.positional.length() >= 3 {
        Some(cfg.positional[2])
      } else {
        None
      }
      let report = check_or_error(
        cfg.positional[0],
        cfg.positional[1],
        budget,
        cfg.warn_percent,
      )
      println(report.text)
      report.code
    }
  } else if cfg.positional.length() == 0 {
    print_usage()
    0
  } else if cfg.positional.length() == 1 {
    println("错误: 需要 <用量记录> <单价表> [预算微元]")
    3
  } else {
    let budget = if cfg.positional.length() >= 3 {
      Some(cfg.positional[2])
    } else {
      None
    }
    let report = report_or_error(
      cfg.positional[0],
      cfg.positional[1],
      budget,
      cfg.warn_percent,
      cfg.with_csv,
      cfg.color,
    )
    println(report.text)
    report.code
  }
}

///|
fn main {
  let args = @env.args()
  let parsed : Config? = Some(parse_args(args)) catch {
    Failure(msg) => {
      println("错误: " + @lib.sanitize_terminal(msg))
      println("")
      print_usage()
      None
    }
    _ => None
  }
  match parsed {
    None => @env.exit(3)
    Some(cfg) => @env.exit(run(cfg))
  }
}
