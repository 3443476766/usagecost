// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 3443476766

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
fn wants_json_flag(args : Array[String]) -> Bool {
  let mut wanted = false
  for i = 1; i < args.length(); i = i + 1 {
    if args[i] == "--json" {
      wanted = true
    }
  }
  wanted
}
