// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 3443476766

///|
/// 测试用的薄封装：只取报表正文，颜色关闭，便于逐字比对。
fn text_of(
  usage_arg : String,
  price_arg : String,
  budget_arg : String?,
  warn_percent : Int32,
  with_csv : Bool,
) -> String {
  report_or_error(
    usage_arg, price_arg, budget_arg, warn_percent, with_csv, false,
  ).text
}

///|
/// 报表内容逐字比对：给定输入，输出必须完全一致。
test "报表：两项目两模型，逐字一致" {
  let got = text_of(
    "2026-12-01,alpha,model-a,1000,500;2026-12-01,beta,model-b,2000,1000",
    "model-a,150,600;model-b,28,42",
    Some("1000"),
    0,
    false,
  )
  let want = "usagecost 报表\n" +
    "记录数: 2\n" +
    "总花费: 0.000548 元 (548 微元)\n" +
    "\n" +
    "按项目\n" +
    "  alpha  0.000450 元\n" +
    "  beta  0.000098 元\n" +
    "\n" +
    "按模型\n" +
    "  model-a  0.000450 元\n" +
    "  model-b  0.000098 元\n" +
    "\n" +
    "预算: 0.001000 元 -> 正常\n"
  assert_eq(got, want)
}

///|
/// 预算小于花费时必须判超支，且预算值原样回显。
test "超支判定：预算 100 微元，花费 450 微元" {
  let got = text_of(
    "2026-12-01,alpha,model-a,1000,500",
    "model-a,150,600",
    Some("100"),
    0,
    false,
  )
  let want = "usagecost 报表\n" +
    "记录数: 1\n" +
    "总花费: 0.000450 元 (450 微元)\n" +
    "\n" +
    "按项目\n" +
    "  alpha  0.000450 元\n" +
    "\n" +
    "按模型\n" +
    "  model-a  0.000450 元\n" +
    "\n" +
    "预算: 0.000100 元 -> 超支\n" +
    "\n" +
    banner_rule +
    "  [超支] 已用 450.0%，超出 0.000350 元\n" +
    banner_rule
  assert_eq(got, want)
}

///|
/// 零用量不产生花费，也不应报错。
test "零用量：总花费为 0" {
  let got = text_of(
    "2026-12-01,alpha,model-a,0,0",
    "model-a,150,600",
    None,
    0,
    false,
  )
  let want = "usagecost 报表\n" +
    "记录数: 1\n" +
    "总花费: 0.000000 元 (0 微元)\n" +
    "\n" +
    "按项目\n" +
    "  alpha  0.000000 元\n" +
    "\n" +
    "按模型\n" +
    "  model-a  0.000000 元\n"
  assert_eq(got, want)
}

///|
/// CSV 追加在报表末尾，字段为 key,amount_micro,amount_yuan。
test "CSV 追加：按项目汇总" {
  let got = text_of(
    "2026-12-01,alpha,model-a,1000,500",
    "model-a,150,600",
    None,
    0,
    true,
  )
  let want = "usagecost 报表\n" +
    "记录数: 1\n" +
    "总花费: 0.000450 元 (450 微元)\n" +
    "\n" +
    "按项目\n" +
    "  alpha  0.000450 元\n" +
    "\n" +
    "按模型\n" +
    "  model-a  0.000450 元\n" +
    "\n" +
    "key,amount_micro,amount_yuan\n" +
    "alpha,450,0.000450\n"
  assert_eq(got, want)
}

///|
/// 未知模型必须明确报错，不能静默算成 0。
test "未知模型：明确报错" {
  let got = text_of(
    "2026-12-01,alpha,no-such-model,10,10",
    "model-a,150,600",
    None,
    0,
    false,
  )
  assert_eq(got, "错误: unknown model: no-such-model\n")
}

///|
/// 用量记录为空时给出可读错误，而不是空报表。
test "空用量记录：报错而不是空报表" {
  let got = text_of(";", "model-a,150,600", None, 0, false)
  assert_eq(got, "错误: 没有用量记录\n")
}

///|
/// 单价表为空时同样明确报错。
test "空单价表：报错" {
  let got = text_of("2026-12-01,a,model-a,10,10", ";", None, 0, false)
  assert_eq(got, "错误: 没有单价记录\n")
}

///|
/// 字段数不足时，错误信息要包含实际字段数与原始行，便于定位。
test "字段不足：错误信息含原始行" {
  let got = text_of("2026-12-01,alpha", "model-a,150,600", None, 0, false)
  assert_eq(
    got, "错误: usage line needs 5 fields (date,project,model,input_tokens,output_tokens), got 2: 2026-12-01,alpha\n",
  )
}

///|
/// 启用预警且已用比例越过预警线时，判定为预警并回显已用比例与预警线。
test "预警：已用 90% 越过 80% 预警线" {
  let got = text_of(
    "2026-12-01,alpha,model-a,1000,500",
    "model-a,150,600",
    Some("500"),
    80,
    false,
  )
  let want = "usagecost 报表\n" +
    "记录数: 1\n" +
    "总花费: 0.000450 元 (450 微元)\n" +
    "\n" +
    "按项目\n" +
    "  alpha  0.000450 元\n" +
    "\n" +
    "按模型\n" +
    "  model-a  0.000450 元\n" +
    "\n" +
    "预算: 0.000500 元 -> 预警 (已用 90.0%，预警线 80%)\n" +
    "\n" +
    banner_rule +
    "  [预警] 已用 90.0%，预警线 80%，距预算还剩 0.000050 元\n" +
    banner_rule
  assert_eq(got, want)
}

///|
/// 启用预警但未达预警线时仍是正常，同时回显已用比例。
test "预警：已用 45% 未到 80% 判正常" {
  let got = text_of(
    "2026-12-01,alpha,model-a,1000,500",
    "model-a,150,600",
    Some("1000"),
    80,
    false,
  )
  assert_eq(
    got,
    "usagecost 报表\n" +
    "记录数: 1\n" +
    "总花费: 0.000450 元 (450 微元)\n" +
    "\n" +
    "按项目\n" +
    "  alpha  0.000450 元\n" +
    "\n" +
    "按模型\n" +
    "  model-a  0.000450 元\n" +
    "\n" +
    "预算: 0.001000 元 -> 正常 (已用 45.0%，预警线 80%)\n",
  )
}

///|
/// 全角逗号与多余空格不应导致报表失败。
test "宽容输入：全角逗号与空格仍能出报表" {
  let got = text_of(
    "2026-12-01， alpha , model-a , 1000 , 500 ;",
    "model-a，150，600",
    Some("1000"),
    0,
    false,
  )
  assert_eq(
    got,
    "usagecost 报表\n" +
    "记录数: 1\n" +
    "总花费: 0.000450 元 (450 微元)\n" +
    "\n" +
    "按项目\n" +
    "  alpha  0.000450 元\n" +
    "\n" +
    "按模型\n" +
    "  model-a  0.000450 元\n" +
    "\n" +
    "预算: 0.001000 元 -> 正常\n",
  )
}

///|
/// 换行分隔的多条记录等价于分号分隔。
test "宽容输入：换行分隔多条记录" {
  let got = text_of(
    "2026-12-01,alpha,model-a,1000,500\n2026-12-01,beta,model-b,2000,1000",
    "model-a,150,600;model-b,28,42",
    None,
    0,
    false,
  )
  assert_eq(
    got,
    "usagecost 报表\n" +
    "记录数: 2\n" +
    "总花费: 0.000548 元 (548 微元)\n" +
    "\n" +
    "按项目\n" +
    "  alpha  0.000450 元\n" +
    "  beta  0.000098 元\n" +
    "\n" +
    "按模型\n" +
    "  model-a  0.000450 元\n" +
    "  model-b  0.000098 元\n",
  )
}

///|
/// 三条记录分别用换行、半角分号、全角分号分隔，混在同一条输入里，
/// 末尾再挂一个多余的全角分号，结果应与规整输入完全一致。
test "宽容输入：三种分隔符混用且末尾有残留" {
  let got = text_of(
    "2026-12-01,alpha,model-a,1000,500；2026-12-02,beta,model-a,2000,1000;\n2026-12-03,gamma,model-a,1000,200 ;；",
    "model-a,150,600",
    Some("2000"),
    0,
    false,
  )
  assert_eq(
    got,
    "usagecost 报表\n" +
    "记录数: 3\n" +
    "总花费: 0.001620 元 (1620 微元)\n" +
    "\n" +
    "按项目\n" +
    "  alpha  0.000450 元\n" +
    "  beta  0.000900 元\n" +
    "  gamma  0.000270 元\n" +
    "\n" +
    "按模型\n" +
    "  model-a  0.001620 元\n" +
    "\n" +
    "预算: 0.002000 元 -> 正常\n",
  )
}

///|
/// 空行和连着写的分隔符不产生空记录，否则会被当作字段不足报错。
test "记录拆分：空行与连续分隔符不产生空记录" {
  assert_eq(
    split_records("\n；;\n \n2026-12-01,alpha,model-a,1,2;;").length(),
    1,
  )
  assert_eq(split_records("  \n；; \n").length(), 0)
}

///|
/// 选项名写错时要报「未知选项」，不能悄悄当成预算参数。
test "参数解析：未知选项直接报错" {
  let caught = try {
    let _ = parse_args(["usagecost", "2026-12-01,a,m,1,2", "m,1,2", "--csvv"])
    false
  } catch {
    Failure(msg) => msg.contains("未知选项") && msg.contains("--csvv")
    _ => false
  }
  assert_true(caught)
}

///|
/// `--warn abc` 以前会 panic 成 `invalid syntax`，现在必须是可读报错。
test "参数解析：--warn 后面不是整数时给出可读报错" {
  let caught = try {
    let _ = parse_args(["usagecost", "u", "p", "--warn", "abc"])
    false
  } catch {
    Failure(msg) => msg.contains("预警线必须是 0-100 的整数")
    _ => false
  }
  assert_true(caught)
}

///|
test "参数解析：--warn 缺值时提示需要整数" {
  let caught = try {
    let _ = parse_args(["usagecost", "u", "p", "--warn"])
    false
  } catch {
    Failure(msg) => msg.contains("需要跟一个 0-100 的整数")
    _ => false
  }
  assert_true(caught)
}

///|
/// 选项写在哪一段都行，位置参数顺序不乱。
test "参数解析：选项与位置参数可以交错" {
  let cfg = parse_args([
    "usagecost", "--csv", "2026-12-01,a,m,1,2", "--no-color", "m,1,2", "--warn",
    "80",
  ])
  assert_eq(cfg.positional.length(), 2)
  assert_eq(cfg.positional[0], "2026-12-01,a,m,1,2")
  assert_eq(cfg.positional[1], "m,1,2")
  assert_eq(cfg.warn_percent, 80)
  assert_true(cfg.with_csv)
  assert_false(cfg.color)
  assert_false(cfg.show_version)
}

///|
test "参数解析：--version 单独生效，不需要位置参数" {
  let cfg = parse_args(["usagecost", "--version"])
  assert_true(cfg.show_version)
  assert_eq(cfg.positional.length(), 0)
}

///|
/// 预算字段不是整数时，报错要指向预算，而不是笼统的 invalid syntax。
test "预算不是整数：报错指向预算字段" {
  let got = text_of("2026-12-01,a,m,1,2", "m,1,2", Some("10x"), 0, false)
  assert_true(got.contains("预算必须是整数微元"))
  assert_true(got.contains("10x"))
}

///|
/// 花费正好等于预算：不能判超支，退出码必须是 0。
test "边界：花费恰好等于预算判正常" {
  let r = report_or_error(
    "2026-12-01,alpha,model-a,1000,500",
    "model-a,150,600",
    Some("450"),
    0,
    false,
    false,
  )
  assert_eq(r.code, 0)
  assert_true(r.text.contains("预算: 0.000450 元 -> 正常"))
}

///|
/// 零用量配预算：占比 0.0%，不应触发预警。
test "边界：零用量配预算仍是正常" {
  let r = report_or_error(
    "2026-12-01,alpha,model-a,0,0",
    "model-a,150,600",
    Some("1000"),
    80,
    false,
    false,
  )
  assert_eq(r.code, 0)
  assert_true(
    r.text.contains(
      "预算: 0.001000 元 -> 正常 (已用 0.0%，预警线 80%)",
    ),
  )
}

///|
/// 预算填 0 等于没有预算：占比无从计算，文案不能写成「已用 0.0%」。
test "边界：预算为 0 时不打印占比" {
  let r = report_or_error(
    "2026-12-01,alpha,model-a,1000,500",
    "model-a,150,600",
    Some("0"),
    80,
    false,
    false,
  )
  assert_eq(r.code, 2)
  assert_true(
    r.text.contains(
      "预算: 0.000000 元 -> 超支 (预算为 0，不计占比)",
    ),
  )
  assert_false(r.text.contains("已用 0.0%"))
  assert_true(r.text.contains("[超支] 预算为 0，超出 0.000450 元"))
}

///|
/// 预警线 100%：刚好用满预算才算预警，且不升级为超支。
test "边界：预警线 100% 时用满预算判预警" {
  let r = report_or_error(
    "2026-12-01,alpha,model-a,1000,500",
    "model-a,150,600",
    Some("450"),
    100,
    false,
    false,
  )
  assert_eq(r.code, 1)
  assert_true(r.text.contains("-> 预警 (已用 100.0%，预警线 100%)"))
  assert_true(r.text.contains("[预警] 已用 100.0%，预警线 100%"))
}

///|
/// 预警线 100%：差 1 微元没到线，必须判正常。
test "边界：预警线 100% 时差一元内仍判正常" {
  let r = report_or_error(
    "2026-12-01,alpha,model-a,1000,500",
    "model-a,150,600",
    Some("451"),
    100,
    false,
    false,
  )
  assert_eq(r.code, 0)
  assert_true(
    r.text.contains(
      "预算: 0.000451 元 -> 正常 (已用 99.7%，预警线 100%)",
    ),
  )
}

///|
/// 多余的位置参数不能静默丢弃，必须明确报错。
test "参数解析：多余位置参数报错" {
  let caught = try {
    let _ = parse_args([
      "usagecost", "2026-12-01,a,m,1,2", "m,1,2", "100", "extra",
    ])
    false
  } catch {
    Failure(msg) =>
      msg.contains("位置参数过多") &&
      msg.contains("extra") &&
      msg.contains("3")
    _ => false
  }
  assert_true(caught)
}

///|
/// 预算为负数时给出明确报错并以输入错误退出。
test "预算为负数：明确报错" {
  let r = report_or_error(
    "2026-12-01,alpha,model-a,1000,500",
    "model-a,150,600",
    Some("-5"),
    0,
    false,
    false,
  )
  assert_eq(r.code, 3)
  assert_eq(r.text, "错误: 预算不能为负数: -5\n")
}

///|
/// project 以 = 开头时，CSV 列补单引号，避免被表格软件当公式执行。
test "CSV 注入：项目名 =1+1 被转义" {
  let got = text_of(
    "2026-12-05,=1+1,model-a,1000,500",
    "model-a,150,600",
    None,
    0,
    true,
  )
  assert_true(got.contains("\n'=1+1,450,0.000450\n"))
  assert_false(got.contains("\n=1+1,450,0.000450\n"))
}

///|
/// 795,365 输出 token @2700 应算出正数，而不是溢出翻负。
test "计价：大额 token 不溢出" {
  let got = text_of(
    "2026-12-05,alpha,model-a,0,795365",
    "model-a,800,2700",
    None,
    0,
    false,
  )
  assert_true(got.contains("总花费: 2.147485 元 (2147485 微元)"))
}

///|
/// 负数 token 属于输入错误，退出码 3，不能算出负数金额。
test "负数 token：输入错误退出码 3" {
  let r = report_or_error(
    "2026-12-05,alpha,model-a,-100,0",
    "model-a,150,600",
    None,
    0,
    false,
    false,
  )
  assert_eq(r.code, 3)
  assert_true(r.text.contains("输入 token 数 不能为负数"))
}

///|
/// 多个多余位置参数都要出现在报错里，便于用户定位。
test "参数解析：多个多余位置参数按空格拼接" {
  let caught = try {
    let _ = parse_args(["usagecost", "u", "p", "100", "x", "y"])
    false
  } catch {
    Failure(msg) => msg.contains("x y")
    _ => false
  }
  assert_true(caught)
}

///|
test "参数解析：--check 被识别为调用前预算检查" {
  let cfg = parse_args([
    "usagecost", "--check", "2026-12-06,alpha,model-a,2000,800", "model-a,800,2700",
    "10000",
  ])
  assert_true(cfg.check)
  assert_eq(cfg.positional.length(), 3)
}

///|
/// 调用前检查：已发生用量 + 本次上限用量（output_tokens 填 max_tokens）合计不超预算就放行。
test "调用前检查：已花 3120 + 本次最坏 3760 <= 预算 10000，放行退出码 0" {
  let r = check_or_error(
    "2026-12-05,合同模板,doubao-seed-2.1-lite,1200,800;2026-12-06,合同模板,doubao-seed-2.1-lite,2000,800",
    "doubao-seed-2.1-lite,800,2700",
    Some("10000"),
    0,
  )
  assert_eq(r.code, 0)
  assert_true(r.text.contains("记录数: 2"))
  assert_true(r.text.contains("最坏花费: 0.006880 元 (6880 微元)"))
  assert_true(r.text.contains("结论: 放行，距预算还剩 0.003120 元"))
}

///|
/// 把本次调用的 max_tokens 从 800 提到 2000：最坏花费 10120 > 10000，必须在调用前拦停。
test "调用前检查：max_tokens 提到 2000 后最坏 10120 > 10000，拦停退出码 2" {
  let r = check_or_error(
    "2026-12-05,合同模板,doubao-seed-2.1-lite,1200,800;2026-12-06,合同模板,doubao-seed-2.1-lite,2000,2000",
    "doubao-seed-2.1-lite,800,2700",
    Some("10000"),
    0,
  )
  assert_eq(r.code, 2)
  assert_true(r.text.contains("最坏花费: 0.010120 元 (10120 微元)"))
  assert_true(
    r.text.contains("结论: 拦停，最坏花费超出预算 0.000120 元"),
  )
}

///|
/// 上限估算比普通计价更保守：1 token × 999 微元/千 token 普通计价舍成 0，
/// 预算 1 微元时普通计价会说正常，但调用前检查必须按 2 微元拦停。
test "调用前检查：向上取整比普通计价保守，预算 1 微元也拦停" {
  let usage = "2026-12-06,alpha,model-a,1,1"
  let price = "model-a,999,999"
  assert_eq(text_of(usage, price, Some("1"), 0, false).contains("正常"), true)
  let r = check_or_error(usage, price, Some("1"), 0)
  assert_eq(r.code, 2)
  assert_true(r.text.contains("最坏花费: 0.000002 元 (2 微元)"))
}

///|
test "调用前检查：没给预算属于输入错误，退出码 3" {
  let r = check_or_error(
    "2026-12-06,alpha,model-a,2000,800",
    "model-a,800,2700",
    None,
    0,
  )
  assert_eq(r.code, 3)
  assert_true(r.text.contains("--check 必须提供预算微元"))
}

///|
/// 到预警线只提示、不拦：预算 8000 的 80% 是 6400，最坏 6880 已越线，但仍放行。
test "调用前检查：到预警线只提示仍放行，退出码 0" {
  let r = check_or_error(
    "2026-12-05,合同模板,doubao-seed-2.1-lite,1200,800;2026-12-06,合同模板,doubao-seed-2.1-lite,2000,800",
    "doubao-seed-2.1-lite,800,2700",
    Some("8000"),
    80,
  )
  assert_eq(r.code, 0)
  assert_true(r.text.contains("结论: 放行"))
  assert_true(
    r.text.contains("提示: 最坏花费已达预警线 80%（仍放行）"),
  )
}

///|
fn parse_error_msg(args : Array[String]) -> String {
  try {
    let _ = parse_args(args)
    ""
  } catch {
    Failure(msg) => msg
    _ => ""
  }
}

///|
fn maxed_usage_arg(n : Int32) -> String {
  let out = StringBuilder::StringBuilder()
  for i = 0; i < n; i = i + 1 {
    if i > 0 {
      out.write_char(';')
    }
    out.write_string("2026-12-05,a,m,1000000000,1000000000")
  }
  out.to_string()
}

///|
test "重复报价：报表与调用前检查都退出码 3，不能静默取第一条" {
  let r = report_or_error(
    "2026-12-01,a,m,1000,0",
    "m,1000,0;m,1,0",
    Some("1000"),
    0,
    false,
    false,
  )
  assert_eq(r.code, 3)
  assert_true(r.text.contains("重复报价"))
  assert_false(r.text.contains("总花费"))
  let c = check_or_error(
    "2026-12-01,a,m,1000,0;2026-12-02,b,m,1000000000,0",
    "m,1000,0;m,1,0",
    Some("1000"),
    0,
  )
  assert_eq(c.code, 3)
  assert_true(c.text.contains("重复报价"))
  assert_false(c.text.contains("结论"))
}

///|
test "终端注入：项目名带 ESC 时报表与检查都拒绝且不回显原始控制符" {
  let usage = "2026-12-01,a\u{1b}[31mRED,m,1000,0"
  let r = report_or_error(usage, "m,1000,0", None, 0, false, false)
  assert_eq(r.code, 3)
  assert_true(r.text.contains("控制字符"))
  assert_false(r.text.contains("\u{1b}"))
  let c = check_or_error(usage, "m,1000,0", Some("1000"), 0)
  assert_eq(c.code, 3)
  assert_false(c.text.contains("\u{1b}"))
  // 数值解析失败原本会把整个字段拼进错误信息，也必须清理掉 ESC。
  let bad_num = report_or_error(
    "2026-12-01,a,m,1,2\u{1b}[2J",
    "m,1,2",
    None,
    0,
    false,
    false,
  )
  assert_eq(bad_num.code, 3)
  assert_true(bad_num.text.contains("必须是整数"))
  assert_false(bad_num.text.contains("\u{1b}"))
  assert_true(bad_num.text.contains("2?[2J"))
}

///|
test "累计上限：边界可加，越界明确报错而不是回绕" {
  assert_eq(add_total(max_total_micro - 1L, 1L), max_total_micro)
  let msg = try {
    let _ = add_total(max_total_micro, 1L)
    ""
  } catch {
    Failure(m) => m
    _ => ""
  }
  assert_true(msg.contains("累计金额超出支持范围"))
}

///|
test "累计上限：报表边界 4611 条可核算，4612 条报错不退化为负数" {
  let price = "m,1000000,1000000"
  let ok = report_or_error(maxed_usage_arg(4611), price, None, 0, false, false)
  assert_eq(ok.code, 0)
  assert_true(
    ok.text.contains(
      "总花费: 9222000000.000000 元 (9222000000000000 微元)",
    ),
  )
  let over = report_or_error(
    maxed_usage_arg(4612),
    price,
    None,
    0,
    false,
    false,
  )
  assert_eq(over.code, 3)
  assert_true(over.text.contains("累计金额超出支持范围"))
  assert_false(over.text.contains("总花费"))
}

///|
test "累计上限：调用前检查超限也报错，不因回绕而误放行" {
  let r = check_or_error(
    maxed_usage_arg(4612),
    "m,1000000,1000000",
    Some("9223372036854775807"),
    0,
  )
  assert_eq(r.code, 3)
  assert_true(r.text.contains("累计金额超出支持范围"))
  assert_false(r.text.contains("结论"))
}

///|
test "参数解析：--warn 超出 0-100 直接报错，不再静默截断" {
  for bad in ["-1", "101", "999999999999"] {
    let msg = parse_error_msg([
      "usagecost", "2026-12-01,a,m,1,2", "m,1,2", "--warn", bad,
    ])
    assert_true(msg.contains("预警线必须是 0-100 的整数"))
  }
  let low = parse_args([
    "usagecost", "2026-12-01,a,m,1,2", "m,1,2", "--warn", "0",
  ])
  let high = parse_args([
    "usagecost", "2026-12-01,a,m,1,2", "m,1,2", "--warn", "100",
  ])
  assert_eq(low.warn_percent, 0)
  assert_eq(high.warn_percent, 100)
}

///|
test "参数解析：--check 与 --csv 互斥，两种顺序都拒绝" {
  for
    args in [
      ["usagecost", "--check", "--csv", "u", "p", "100"],
      ["usagecost", "--csv", "--check", "u", "p", "100"],
    ] {
    let msg = parse_error_msg(args)
    assert_true(msg.contains("--check 不支持与 --csv 同时使用"))
  }
  // --version 保持短路径：只显示版本，不因同时带的选项报错。
  let cfg = parse_args(["usagecost", "--version", "--check", "--csv"])
  assert_true(cfg.show_version)
}

///|
test "参数解析：未知选项提示同时列出 --check" {
  let msg = parse_error_msg(["usagecost", "u", "p", "100", "--bogus"])
  assert_true(msg.contains("未知选项"))
  assert_true(msg.contains("--check"))
}

///|
test "退出码：只给一条位置参数时返回 3，零参数仍显示用法返回 0" {
  let missing = parse_args(["usagecost", "2026-12-01,a,m,1,2"])
  assert_eq(run(missing), 3)
  let no_args = parse_args(["usagecost"])
  assert_eq(run(no_args), 0)
}

///|
test "版本：CLI 版本号已更新为 0.1.5" {
  assert_eq(version, "0.1.5")
}

///|
test "JSON 报表：普通预算逐字一致、单行、无终端颜色" {
  let r = build_report_json(
    "2026-12-01,alpha,model-a,1000,500",
    "model-a,150,600",
    Some("1000"),
    80,
  )
  let want = "{\"schema_version\":1,\"mode\":\"report\",\"records\":1," +
    "\"total_micro\":450,\"total_yuan\":\"0.000450\"," +
    "\"by_project\":[{\"key\":\"alpha\",\"amount_micro\":450,\"amount_yuan\":\"0.000450\"}]," +
    "\"by_model\":[{\"key\":\"model-a\",\"amount_micro\":450,\"amount_yuan\":\"0.000450\"}]," +
    "\"budget\":{\"limit_micro\":1000,\"limit_yuan\":\"0.001000\",\"verdict\":\"normal\"," +
    "\"warn_percent\":80,\"used_percent\":\"45.0%\"}}"
  assert_eq(r.code, 0)
  assert_eq(r.text, want)
  assert_false(r.text.contains("\n"))
  assert_false(r.text.contains("\u{1b}"))
}

///|
test "JSON 报表：无预算为 null，0 预算不计占比，预警/超支退出码保持原语义" {
  let none = build_report_json(
    "2026-12-01,alpha,model-a,1000,500",
    "model-a,150,600",
    None,
    0,
  )
  assert_eq(none.code, 0)
  assert_true(none.text.contains("\"budget\":null"))
  let zero = build_report_json(
    "2026-12-01,alpha,model-a,1000,500",
    "model-a,150,600",
    Some("0"),
    80,
  )
  assert_eq(zero.code, 2)
  assert_true(
    zero.text.contains(
      "\"verdict\":\"over\",\"warn_percent\":80,\"used_percent\":null",
    ),
  )
  let warn = build_report_json(
    "2026-12-01,alpha,model-a,1000,500",
    "model-a,150,600",
    Some("500"),
    80,
  )
  assert_eq(warn.code, 1)
  assert_true(warn.text.contains("\"verdict\":\"warn\""))
  assert_true(warn.text.contains("\"used_percent\":\"90.0%\""))
}

///|
test "JSON 转义：引号、反斜杠、常用控制符与其余控制字符均为合法转义" {
  let raw = "a\"b\\c\n\t\r\u{8}\u{c}\u{1}\u{1f}"
  let want = "a\\\"b\\\\c\\n\\t\\r\\b\\f\\u0001\\u001f"
  assert_eq(json_escape(raw), want)
  let json = error_report("bad \"x\"\n", true)
  assert_eq(json.code, 3)
  assert_true(json.text.contains("\"error\":\"bad \\\"x\\\"?\""))
}

///|
test "JSON 错误：适配层保持退出码 3，且清理控制符后仍可安全嵌入" {
  let bad = report_or_error_mode(
    "\u{1b}[31m",
    "model-a,150,600",
    None,
    0,
    false,
    false,
    true,
  )
  assert_eq(bad.code, 3)
  assert_false(bad.text.contains("\u{1b}"))
  assert_true(bad.text.contains("\"error\":\""))
  assert_true(bad.text.has_suffix("}"))
  assert_false(bad.text.contains("\n"))
  let missing = check_or_error_mode("u", "m,1,2", Some(""), 0, true)
  assert_eq(missing.code, 3)
  assert_true(missing.text.contains("预算必须是整数微元"))
  assert_false(missing.text.contains("结论"))
}

///|
test "JSON 检查：放行、预警、拦停及 delta 正负零" {
  let allow = build_check_json(
    "2026-12-01,alpha,model-a,1000,500",
    "model-a,150,600",
    Some("1000"),
    50,
  )
  assert_eq(allow.code, 0)
  assert_false(allow.text.contains("\n"))
  assert_true(
    allow.text.contains(
      "\"mode\":\"check\",\"records\":1,\"worst_micro\":450,\"worst_yuan\":\"0.000450\"," +
      "\"limit_micro\":1000,\"limit_yuan\":\"0.001000\",\"decision\":\"allow\"," +
      "\"delta_micro\":550,\"delta_yuan\":\"0.000550\",\"warn_percent\":50,\"warning\":false",
    ),
  )
  let warn = build_check_json(
    "2026-12-01,alpha,model-a,1000,500",
    "model-a,150,600",
    Some("450"),
    100,
  )
  assert_eq(warn.code, 0)
  assert_true(warn.text.contains("\"delta_micro\":0"))
  assert_true(warn.text.contains("\"warning\":true"))
  let block = build_check_json(
    "2026-12-01,alpha,model-a,1000,500",
    "model-a,150,600",
    Some("400"),
    80,
  )
  assert_eq(block.code, 2)
  assert_true(block.text.contains("\"decision\":\"block\""))
  assert_true(block.text.contains("\"delta_micro\":-50"))
  assert_true(block.text.contains("\"delta_yuan\":\"-0.000050\""))
  assert_true(block.text.contains("\"warning\":false"))
}

///|
test "参数解析：--json 开关、互斥校验与旧选项不冲突" {
  let cfg = parse_args(["usagecost", "u", "p", "--json"])
  assert_true(cfg.json)
  assert_false(cfg.with_csv)
  let normal = parse_args(["usagecost", "u", "p"])
  assert_false(normal.json)
  for
    args in [
      ["usagecost", "--json", "--csv", "u", "p"],
      ["usagecost", "--csv", "--json", "u", "p"],
    ] {
    let msg = parse_error_msg(args)
    assert_true(msg.contains("--json 不支持与 --csv 同时使用"))
  }
  let version_first = parse_args(["usagecost", "--version", "--json", "--csv"])
  assert_true(version_first.show_version)
  let plain_missing = parse_args(["usagecost", "--json"])
  assert_eq(run(plain_missing), 3)
}
