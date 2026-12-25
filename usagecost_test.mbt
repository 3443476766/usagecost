// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 3443476766

///|
test "单笔计价：整数微元，逐元精确" {
  let u : @usagecost.Usage = {
    date: "2026-12-01",
    project: "demo",
    model: "model-a",
    input_tokens: 1000,
    output_tokens: 500,
  }
  let p : @usagecost.Price = {
    model: "model-a",
    input_micro_per_ktoken: 150,
    output_micro_per_ktoken: 600,
  }
  // 输入 1000*150/1000 = 150；输出 500*600/1000 = 300；合计 450 微元
  assert_eq(@usagecost.cost_micro(u, p), 450)
}

///|
test "零用量不产生花费" {
  let u : @usagecost.Usage = {
    date: "2026-12-01",
    project: "demo",
    model: "m",
    input_tokens: 0,
    output_tokens: 0,
  }
  let p : @usagecost.Price = {
    model: "m",
    input_micro_per_ktoken: 150,
    output_micro_per_ktoken: 600,
  }
  assert_eq(@usagecost.cost_micro(u, p), 0)
}

///|
test "按项目归集：同名相加，异名分开" {
  let pairs : Array[(String, Int64)] = [("a", 100), ("b", 50), ("a", 25)]
  let got = @usagecost.group_sum(pairs)
  assert_eq(got.length(), 2)
  assert_eq(got[0].0, "a")
  assert_eq(got[0].1, 125)
  assert_eq(got[1].0, "b")
  assert_eq(got[1].1, 50)
}

///|
test "预算判定：等于预算不算超支" {
  assert_false(@usagecost.verdict(100, 100).over)
  assert_true(@usagecost.verdict(101, 100).over)
  assert_eq(@usagecost.verdict(101, 100).limit_micro, 100)
}

///|
test "金额格式化：六位小数补零" {
  assert_eq(@usagecost.fmt_micro(0), "0.000000")
  assert_eq(@usagecost.fmt_micro(450), "0.000450")
  assert_eq(@usagecost.fmt_micro(1000000), "1.000000")
  assert_eq(@usagecost.fmt_micro(1234567), "1.234567")
}

///|
test "解析用量行：字段个数不对要报错" {
  let ok = @usagecost.parse_usage_line("2026-12-01,demo,m,10,20")
  assert_eq(ok.project, "demo")
  assert_eq(ok.input_tokens, 10)
  let failed = try {
    let _ = @usagecost.parse_usage_line("2026-12-01,demo,m")
    false
  } catch {
    _ => true
  }
  assert_true(failed)
}

///|
test "未知模型必须报错，不做静默兜底" {
  let prices : Array[@usagecost.Price] = [
    { model: "a", input_micro_per_ktoken: 1, output_micro_per_ktoken: 2, },
  ]
  let caught = try {
    let _ = @usagecost.find_price(prices, "b")
    false
  } catch {
    _ => true
  }
  assert_true(caught)
}

///|
test "预警：未达预警线判正常" {
  // 预算 1000，预警线 80% = 800；花费 450 < 800
  let v = @usagecost.verdict_with_warn(450, 1000, 80)
  assert_false(v.over)
  assert_false(v.warn)
  assert_eq(v.warn_micro, 800)
}

///|
test "预警：正好等于预警线就告警" {
  // 预算 1000，预警线 800；花费正好 800
  let v = @usagecost.verdict_with_warn(800, 1000, 80)
  assert_false(v.over)
  assert_true(v.warn)
}

///|
test "预警：超过预算时判超支，不再报预警" {
  let v = @usagecost.verdict_with_warn(1200, 1000, 80)
  assert_true(v.over)
  assert_false(v.warn)
}

///|
test "预警：阈值越界按边界处理" {
  // 超过 100 视为 100：预警线等于预算，只有真到满额才告警
  assert_eq(@usagecost.verdict_with_warn(1000, 1000, 150).warn_micro, 1000)
  assert_true(@usagecost.verdict_with_warn(1000, 1000, 150).warn)
  // 负数与 0 都表示不启用预警
  assert_eq(@usagecost.verdict_with_warn(999, 1000, -10).warn_micro, 0)
  assert_false(@usagecost.verdict_with_warn(999, 1000, -10).warn)
}

///|
test "已用比例：保留一位小数并向下截断" {
  assert_eq(@usagecost.fmt_percent(548, 1000), "54.8%")
  assert_eq(@usagecost.fmt_percent(450, 1000), "45.0%")
  assert_eq(@usagecost.fmt_percent(450, 100), "450.0%")
  assert_eq(@usagecost.fmt_percent(0, 1000), "0.0%")
  // 预算为 0 时不除零崩溃
  assert_eq(@usagecost.fmt_percent(10, 0), "0.0%")
}

///|
test "已用比例：比例极大时也不溢出（全程 Int64）" {
  // 2,268,000 微元 / 1 微元 = 2268000 倍；乘 1000 后的千分比 2,268,000,000 已超 Int32 上限
  assert_eq(@usagecost.fmt_percent(2268000, 1), "226800000.0%")
  // Int32 上限金额配 1 微元预算：千分比 2,147,483,647,000，在 Int64 内仍精确
  assert_eq(@usagecost.fmt_percent(2147483647, 1), "214748364700.0%")
  // 负数（只可能来自溢出或负输入）整体带负号，不会出现「0.-5%」这种错位
  assert_eq(@usagecost.fmt_percent(-15, 1000), "-1.5%")
}

///|
test "逐条取整：输入与输出各自整除一次，小额记录会记为 0" {
  let u : @usagecost.Usage = {
    date: "2026-12-01",
    project: "demo",
    model: "m",
    input_tokens: 1,
    output_tokens: 1,
  }
  let p : @usagecost.Price = {
    model: "m",
    input_micro_per_ktoken: 999,
    output_micro_per_ktoken: 999,
  }
  // 精确值 0.999 + 0.999 = 1.998 微元；两次整除各自向下取整后记为 0 微元（最多差近 2 微元）
  assert_eq(@usagecost.cost_micro(u, p), 0)
}

///|
test "解析宽容：全角逗号与字段空格" {
  let u = @usagecost.parse_usage_line(
    "2026-12-01， alpha , model-a , 1000 , 500",
  )
  assert_eq(u.date, "2026-12-01")
  assert_eq(u.project, "alpha")
  assert_eq(u.model, "model-a")
  assert_eq(u.input_tokens, 1000)
  assert_eq(u.output_tokens, 500)
}

///|
test "解析宽容：单价表也接受全角逗号" {
  let p = @usagecost.parse_price_line("model-a，150，600")
  assert_eq(p.model, "model-a")
  assert_eq(p.input_micro_per_ktoken, 150)
  assert_eq(p.output_micro_per_ktoken, 600)
}

///|
test "解析单价行：字段个数不对要报错并带上原始行" {
  let msg = try {
    let _ = @usagecost.parse_price_line("model-a,150")
    ""
  } catch {
    Failure(m) => m
    _ => ""
  }
  assert_true(msg.contains("price line needs 3 fields"))
  assert_true(msg.contains("model-a,150"))
}

///|
test "求和：空列表为 0，普通列表逐项相加" {
  let empty : Array[Int64] = []
  assert_eq(@usagecost.total_micro(empty), 0)
  assert_eq(@usagecost.total_micro([100, 250, 3]), 353)
}

///|
test "金额格式化：小数部分为五位数时前面补一个零" {
  assert_eq(@usagecost.fmt_micro(10000), "0.010000")
  assert_eq(@usagecost.fmt_micro(12345), "0.012345")
  assert_eq(@usagecost.fmt_micro(99999), "0.099999")
}

///|
test "计价：795,365 输出 token 不再溢出（Int64 全程）" {
  let u : @usagecost.Usage = {
    date: "2026-12-05",
    project: "demo",
    model: "m",
    input_tokens: 0,
    output_tokens: 795365,
  }
  let p : @usagecost.Price = {
    model: "m",
    input_micro_per_ktoken: 800,
    output_micro_per_ktoken: 2700,
  }
  // 795365 * 2700 = 2,147,485,500，中间结果已超 Int32 上限，但 Int64 内正常
  assert_eq(@usagecost.cost_micro(u, p), 2147485)
}

///|
/// 调用前上限估算必须向上取整：普通计价会舍掉的零头，在这里要进位成 1 微元。
test "调用前上限估算：输入输出各自向上取整，不低于精确值" {
  let u : @usagecost.Usage = {
    date: "2026-12-05",
    project: "demo",
    model: "m",
    input_tokens: 1,
    output_tokens: 1,
  }
  let p : @usagecost.Price = {
    model: "m",
    input_micro_per_ktoken: 999,
    output_micro_per_ktoken: 999,
  }
  // 普通计价各自向下取整得 0；上限估算各自进位得 1，合计 2 微元
  assert_eq(@usagecost.cost_micro(u, p), 0)
  assert_eq(@usagecost.cost_micro_upper(u, p), 2)
}

///|
test "调用前上限估算：整除时不变，795,365 输出 token 进位且不溢出" {
  let u : @usagecost.Usage = {
    date: "2026-12-05",
    project: "demo",
    model: "m",
    input_tokens: 1200,
    output_tokens: 795365,
  }
  let p : @usagecost.Price = {
    model: "m",
    input_micro_per_ktoken: 800,
    output_micro_per_ktoken: 2700,
  }
  // 输入 1200*800/1000 = 960（整除）；输出 2,147,485,500/1000 = 2,147,485.5 -> 进位 2,147,486
  assert_eq(@usagecost.cost_micro_upper(u, p), 2148446)
}

///|
test "解析：负数 token 明确报错" {
  let msg = try {
    let _ = @usagecost.parse_usage_line("2026-12-01,demo,m,-100,0")
    ""
  } catch {
    Failure(m) => m
    _ => ""
  }
  assert_true(msg.contains("不能为负数"))
  assert_true(msg.contains("-100"))
}

///|
test "解析：负数单价明确报错" {
  let msg = try {
    let _ = @usagecost.parse_price_line("m,-1,600")
    ""
  } catch {
    Failure(m) => m
    _ => ""
  }
  assert_true(msg.contains("不能为负数"))
}

///|
test "解析：非整数与超上限的 token 都报错" {
  let bad = try {
    let _ = @usagecost.parse_usage_line("2026-12-01,demo,m,abc,0")
    ""
  } catch {
    Failure(m) => m
    _ => ""
  }
  assert_true(bad.contains("必须是整数"))
  assert_true(bad.contains("abc"))
  let too_big = try {
    let _ = @usagecost.parse_usage_line("2026-12-01,demo,m,1000000001,0")
    ""
  } catch {
    Failure(m) => m
    _ => ""
  }
  assert_true(too_big.contains("超出支持范围"))
}

///|
test "CSV：公式开头的项目名补单引号防注入" {
  let csv = @usagecost.render_csv([("=1+1", 5400), ("@cmd", 1)])
  assert_true(csv.contains("\n'=1+1,5400,0.005400\n"))
  assert_true(csv.contains("\n'@cmd,1,0.000001\n"))
}

///|
test "CSV：逗号与双引号按 RFC 4180 转义" {
  let csv = @usagecost.render_csv([("a,b", 1), ("a\"b", 2)])
  assert_true(csv.contains("\"a,b\",1,0.000001\n"))
  assert_true(csv.contains("\"a\"\"b\",2,0.000002\n"))
}

///|
test "预算判定：金额超过 Int32 上限仍正确" {
  let v = @usagecost.verdict_with_warn(3300000000, 4000000000, 80)
  assert_eq(v.warn_micro, 3200000000)
  assert_false(v.over)
  assert_true(v.warn)
  assert_eq(@usagecost.fmt_micro(2147483648), "2147.483648")
}

///|
test "重复报价：同一模型多条价格必须报错，不能静默采用第一条" {
  let prices : Array[@usagecost.Price] = [
    { model: "m", input_micro_per_ktoken: 1, output_micro_per_ktoken: 2, },
    { model: "m", input_micro_per_ktoken: 999, output_micro_per_ktoken: 999, },
  ]
  let msg = try {
    let _ = @usagecost.find_price(prices, "m")
    ""
  } catch {
    Failure(m) => m
    _ => ""
  }
  assert_true(msg.contains("重复报价"))
  assert_true(msg.contains("m"))
  let other : Array[@usagecost.Price] = [
    { model: "m", input_micro_per_ktoken: 1, output_micro_per_ktoken: 2, },
    { model: "n", input_micro_per_ktoken: 3, output_micro_per_ktoken: 4, },
  ]
  assert_eq(@usagecost.find_price(other, "m").input_micro_per_ktoken, 1)
  assert_eq(@usagecost.find_price(other, "n").output_micro_per_ktoken, 4)
}

///|
test "解析：空标签、控制字符、双向文本控制符全部拒绝" {
  let bad_lines = [
    "2026-12-01,,m,1,2", ",a,m,1,2", "2026-12-01,a,,1,2", "2026-12-01,a\u{1b}[31mRED,m,1,2",
    "2026-12-01,a\rb,m,1,2", "2026-12-01,\u{202e}isp,m,1,2", "2026-12-01,a\u{2066}m,1,2",
    "2026-12-01,a\u{feff}m,1,2",
  ]
  let mut rejected = 0
  for line in bad_lines {
    let msg = try {
      let _ = @usagecost.parse_usage_line(line)
      ""
    } catch {
      Failure(m) => m
      _ => ""
    }
    if msg != "" {
      rejected += 1
      assert_false(msg.contains("\u{1b}"))
      assert_false(msg.contains("\u{202e}"))
    }
  }
  assert_eq(rejected, bad_lines.length())
  let price_msg = try {
    let _ = @usagecost.parse_price_line("m\u{1b}[31m,1,2")
    ""
  } catch {
    Failure(m) => m
    _ => ""
  }
  assert_true(price_msg.contains("模型名"))
  assert_false(price_msg.contains("\u{1b}"))
  // 正常中文、全角标点和 emoji 不受影响。
  let ok = @usagecost.parse_usage_line(
    "2026-12-01,合同模板（甲）,模型-A,1,2",
  )
  assert_eq(ok.project, "合同模板（甲）")
  let ok_price = @usagecost.parse_price_line("模型-A,1,2")
  assert_eq(ok_price.model, "模型-A")
}

///|
test "终端清理：去掉 ESC、换行和双向覆盖符，但保留正常字符" {
  let raw = "a\u{1b}[31mRED\nb\u{202e}倒序\u{2028}c"
  let clean = @usagecost.sanitize_terminal(raw)
  assert_eq(clean, "a?[31mRED?b?倒序?c")
  let rows = @usagecost.render_rows("按项目", [("x\u{1b}[2J\u{202e}y", 1)])
  assert_false(rows.contains("\u{1b}"))
  assert_false(rows.contains("\u{202e}"))
  assert_true(rows.contains("x?[2J?y"))
  // 自带标题是可信常量，不做转义。
  assert_eq(@usagecost.sanitize_terminal("中文 123"), "中文 123")
}

///|
test "CSV：前导空白或控制字符后的公式同样补单引号" {
  let csv = @usagecost.render_csv([
    (" =1+1", 1),
    ("\t+2+2", 2),
    ("\u{0}\u{1}-3-3", 3),
    ("@SUM(A1)", 4),
    ("安全项目", 5),
  ])
  assert_true(csv.contains("\n' =1+1,1,0.000001\n"))
  assert_true(csv.contains("\n'\t+2+2,2,0.000002\n"))
  assert_true(csv.contains("\n'\u{0}\u{1}-3-3,3,0.000003\n"))
  assert_true(csv.contains("\n'@SUM(A1),4,0.000004\n"))
  assert_true(csv.contains("\n安全项目,5,0.000005\n"))
}
