// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 3443476766

///|
fn feed(field : Int32, text : String) -> Unit {
  for ch in text {
    push_char(field, ch.to_int())
  }
}

///|
fn result_text() -> String {
  @utf8.decode_lossy(output_bytes.val)
}

///|
test "WASM 桥：报表 JSON 与 CLI 口径一致" {
  reset()
  feed(0, "2026-12-01,合同模板,model-a,1200,800")
  feed(1, "model-a,800,2700")
  feed(2, "1000")
  assert_eq(run(80, 0), 2)
  let expected = "{\"schema_version\":1,\"mode\":\"report\",\"records\":1,\"total_micro\":3120,\"total_yuan\":\"0.003120\",\"by_project\":[{\"key\":\"合同模板\",\"amount_micro\":3120,\"amount_yuan\":\"0.003120\"}],\"by_model\":[{\"key\":\"model-a\",\"amount_micro\":3120,\"amount_yuan\":\"0.003120\"}],\"budget\":{\"limit_micro\":1000,\"limit_yuan\":\"0.001000\",\"verdict\":\"over\",\"warn_percent\":80,\"used_percent\":\"312.0%\"}}"
  assert_eq(result_text(), expected)
  assert_eq(output_len(), @utf8.encode(expected).length())
}

///|
test "WASM 桥：调用前检查达到预警线仍放行" {
  reset()
  feed(0, "2026-12-01,p,m,1000,500")
  feed(1, "m,1500,2700")
  feed(2, "3000")
  assert_eq(run(80, 1), 0)
  assert_eq(
    result_text(),
    "{\"schema_version\":1,\"mode\":\"check\",\"records\":1,\"worst_micro\":2850,\"worst_yuan\":\"0.002850\",\"limit_micro\":3000,\"limit_yuan\":\"0.003000\",\"decision\":\"allow\",\"delta_micro\":150,\"delta_yuan\":\"0.000150\",\"warn_percent\":80,\"warning\":true}",
  )
  assert_false(result_text().has_prefix("{\"schema_version\":1,\"error\":"))
}

///|
test "WASM 桥：非法输入和非法阈值返回 JSON 错误，reset 清空输出" {
  reset()
  feed(0, "bad,row,m")
  feed(1, "m,10,20")
  assert_eq(run(80, 0), 3)
  assert_true(result_text().has_prefix("{\"schema_version\":1,\"error\":"))
  reset()
  assert_eq(output_len(), 0)
  assert_eq(run(101, 0), 3)
  assert_true(result_text().has_prefix("{\"schema_version\":1,\"error\":"))
}
