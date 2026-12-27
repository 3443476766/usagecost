// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 3443476766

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
