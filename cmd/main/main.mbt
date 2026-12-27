// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 3443476766

///|
/// 版本号与仓库地址。`moon.mod` 里也有一份版本号，改版本时两处一起改。
let version : String = "0.1.6"

///|
let repo_url : String = "https://github.com/3443476766/usagecost"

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
