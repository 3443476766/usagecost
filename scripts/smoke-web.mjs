// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 3443476766
//
// Integration smoke for the real wasm-gc artifact used by the browser demo.
// Run after scripts/build-web.sh: node scripts/smoke-web.mjs

import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const wasmUrl = new URL("../web/usagecost.wasm", import.meta.url);
const bytes = await readFile(wasmUrl);
const { instance } = await WebAssembly.instantiate(bytes, {});
const wasm = instance.exports;
const decoder = new TextDecoder("utf-8");

for (const name of [
  "usagecost_reset", "usagecost_push_char", "usagecost_run",
  "usagecost_get_len", "usagecost_get_byte",
]) {
  assert.equal(typeof wasm[name], "function", `missing wasm export: ${name}`);
}

function push(field, text) {
  for (const ch of text) wasm.usagecost_push_char(field, ch.codePointAt(0));
}

function run({ usage, price, budget, warn = 80, check = false }) {
  wasm.usagecost_reset();
  push(0, usage);
  push(1, price);
  push(2, budget);
  const code = wasm.usagecost_run(warn, check ? 1 : 0);
  const length = wasm.usagecost_get_len();
  const output = new Uint8Array(length);
  for (let i = 0; i < length; i += 1) output[i] = wasm.usagecost_get_byte(i);
  return { code, data: JSON.parse(decoder.decode(output)) };
}

const usage3 = [
  "2026-12-01,合同审阅,assistant-pro,120000,18000",
  "2026-12-01,合同审阅,lite-1,500000,120000",
  "2026-12-01,知识库问答,lite-1,820000,260000",
].join("\n");
const price = "assistant-pro,800,2700\nlite-1,150,600";
const usage4 = `${usage3}\n2026-12-01,合同审阅,assistant-pro,60000,8192`;

let checks = 0;
function check(name, fn) {
  fn();
  checks += 1;
  console.log(`ok ${checks} - ${name}`);
}

check("报表 normal：总额与预算正常", () => {
  const { code, data } = run({ usage: usage3, price, budget: "1000000" });
  assert.equal(code, 0);
  assert.equal(data.mode, "report");
  assert.equal(data.records, 3);
  assert.equal(data.total_micro, 570600);
  assert.equal(data.total_yuan, "0.570600");
  assert.equal(data.budget.verdict, "normal");
  assert.equal(data.budget.used_percent, "57.0%");
  assert.deepEqual(data.by_project.map((row) => row.amount_micro), [291600, 279000]);
  assert.deepEqual(data.by_model.map((row) => row.amount_micro), [144600, 426000]);
});

check("报表 warn：达到预警线", () => {
  const { code, data } = run({ usage: usage3, price, budget: "650000" });
  assert.equal(code, 1);
  assert.equal(data.budget.verdict, "warn");
  assert.equal(data.budget.used_percent, "87.7%");
});

check("报表 over：已超支", () => {
  const { code, data } = run({ usage: usage3, price, budget: "500000" });
  assert.equal(code, 2);
  assert.equal(data.budget.verdict, "over");
  assert.equal(data.budget.used_percent, "114.1%");
});

check("调用前检查 allow：最坏情况在上限内", () => {
  const { code, data } = run({ usage: usage4, price, budget: "1000000", check: true });
  assert.equal(code, 0);
  assert.equal(data.mode, "check");
  assert.equal(data.records, 4);
  assert.equal(data.worst_micro, 640719);
  assert.equal(data.decision, "allow");
  assert.equal(data.delta_micro, 359281);
  assert.equal(data.warning, false);
});

check("调用前检查 block：最坏情况超预算", () => {
  const { code, data } = run({ usage: usage4, price, budget: "600000", check: true });
  assert.equal(code, 2);
  assert.equal(data.mode, "check");
  assert.equal(data.worst_micro, 640719);
  assert.equal(data.decision, "block");
  assert.equal(data.delta_micro, -40719);
  // warning 只表示“未超预算但达到预警线”；已拦停由 decision/超支表达，两者互斥。
  assert.equal(data.warning, false);
});

check("非法输入返回结构化错误与退出码 3", () => {
  const { code, data } = run({ usage: "bad line", price, budget: "1000000" });
  assert.equal(code, 3);
  assert.match(data.error, /usage line needs 5 fields/);
});

check("非法预警阈值返回错误，reset 清空输出", () => {
  const { code, data } = run({ usage: usage3, price, budget: "1000000", warn: 101 });
  assert.equal(code, 3);
  assert.match(data.error, /0/);
  wasm.usagecost_reset();
  assert.equal(wasm.usagecost_get_len(), 0);
  assert.equal(wasm.usagecost_get_byte(0), 0);
  assert.equal(wasm.usagecost_get_byte(-1), 0);
});

console.log(`web wasm smoke: ${checks} checks passed (${bytes.byteLength} bytes)`);
