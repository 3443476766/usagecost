// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 3443476766

///|
/// 确定性 31 位 LCG（Park–Miller）：同一种子每次产生同一串数，失败可复现。
fn prop_next(state : Ref[Int64]) -> Int64 {
  state.val = (state.val * 16807L + 12345L) % 2147483647L
  state.val
}

///|
/// 性质：上限估算永不低于精确值，且两个分量的向上取整最多多收 2 微元。
test "性质：上限估算不低于精确值且误差不超过 2 微元" {
  let seed : Ref[Int64] = Ref(20261227L)
  let mut i = 0
  while i < 500 {
    let u : @usagecost.Usage = {
      date: "2026-12-27",
      project: "prop",
      model: "m",
      input_tokens: prop_next(seed) % 1000000001L,
      output_tokens: prop_next(seed) % 1000000001L,
    }
    let p : @usagecost.Price = {
      model: "m",
      input_micro_per_ktoken: prop_next(seed) % 1000001L,
      output_micro_per_ktoken: prop_next(seed) % 1000001L,
    }
    let exact = @usagecost.cost_micro(u, p)
    let upper = @usagecost.cost_micro_upper(u, p)
    assert_true(upper >= exact)
    assert_true(upper - exact <= 2L)
    i += 1
  }
}

///|
/// 性质：归集是原金额的守恒重排，键按首次出现排序且不重复。
test "性质：归集不丢钱且保留首次出现顺序" {
  let seed : Ref[Int64] = Ref(7L)
  let mut i = 0
  while i < 120 {
    let keys : Array[String] = ["Atlas", "Boreal", "星河", "project / a", ""]
    let pairs : Array[(String, Int64)] = []
    let expected_keys : Array[String] = []
    let mut expected_total = 0L
    let mut n = 0
    while n < 40 {
      let key : String = keys[(prop_next(seed) % 5L).to_int()]
      let amount = prop_next(seed) % 1000000001L
      pairs.push((key, amount))
      expected_total += amount
      let mut seen = false
      for k in expected_keys {
        if k == key {
          seen = true
        }
      }
      if !seen {
        expected_keys.push(key)
      }
      n += 1
    }
    let got = @usagecost.group_sum(pairs)
    assert_eq(got.length(), expected_keys.length())
    let mut got_total = 0L
    let mut j = 0
    while j < got.length() {
      assert_eq(got[j].0, expected_keys[j])
      got_total += got[j].1
      j += 1
    }
    assert_eq(got_total, expected_total)
    i += 1
  }
}

///|
/// 性质：超支与预警互斥；预警只在阈值大于 0 且确实达到时成立。
test "性质：预算判定互斥且预警线自洽" {
  let seed : Ref[Int64] = Ref(991L)
  let mut i = 0
  while i < 400 {
    let spent = prop_next(seed) % 100000001L
    let limit = if i % 17 == 0 { 0L } else { prop_next(seed) % 100000001L }
    let warn_percent = (prop_next(seed) % 121L).to_int()
    let v = @usagecost.verdict_with_warn(spent, limit, warn_percent)
    assert_eq(v.over, spent > limit)
    assert_false(v.over && v.warn)
    assert_true(v.warn_micro >= 0L)
    assert_true(v.warn_micro <= limit)
    if warn_percent <= 0 {
      assert_false(v.warn)
    }
    if v.warn {
      assert_true(spent >= v.warn_micro)
      assert_true(spent <= limit)
    } else if !v.over && v.warn_micro > 0L && spent >= v.warn_micro {
      // 这是唯一允许“达到阈值却不预警”的情况：阈值被截成 0，已在上面排除。
      // 其余达到预警线的非超支样本必须预警。
      assert_true(false)
    }
    i += 1
  }
}

///|
/// 性质：终端净化幂等，且结果中不残留任何控制字符。
test "性质：终端净化幂等且不残留控制字符" {
  let seed : Ref[Int64] = Ref(314159L)
  let alphabet : Array[String] = [
    "a", "Z", "0", "/", " ", "星河", "é", "\u{1b}", "\u{0}", "\u{7f}", "\n", "\t",
    "\u{202e}", "\u{2028}", "\u{feff}", "🙂",
  ]
  let mut i = 0
  while i < 300 {
    let mut text = ""
    let mut n = 0
    let len = (prop_next(seed) % 21L).to_int()
    while n < len {
      text += alphabet[(prop_next(seed) % 16L).to_int()]
      n += 1
    }
    let clean = @usagecost.sanitize_terminal(text)
    assert_eq(@usagecost.sanitize_terminal(clean), clean)
    for ch in clean {
      assert_false(ch.is_control())
    }
    // 净化只替换危险字符，不改变字符串长度。
    assert_eq(clean.length(), text.length())
    i += 1
  }
}
