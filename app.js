// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 3443476766

// usagecost WebAssembly demo: all accounting happens in the MoonBit core.
// This file only moves text into the wasm buffers and renders the returned JSON.

const WASM_URL = "./usagecost.wasm";
const MAX_BUDGET_MICRO = 9223372036854775n;
const decoder = new TextDecoder("utf-8");

const els = Object.fromEntries([
  "usage", "price", "budget", "warn", "check", "run", "copy", "compute-state",
  "result-mode", "status-pill", "status-text", "error-box", "results-body", "insight",
  "insight-icon", "insight-kicker", "insight-title", "insight-detail",
  "report-summary", "check-summary", "total-yuan", "total-micro", "budget-card",
  "budget-verdict", "budget-used", "budget-progress", "budget-fill", "budget-detail",
  "report-records", "report-groups", "project-rows", "model-rows", "worst-yuan",
  "worst-micro", "decision-card", "decision-badge", "decision-title",
  "decision-detail", "check-budget-card", "check-budget-percent", "check-progress",
  "check-fill", "check-warning", "json-output",
].map((id) => [id, document.getElementById(id)]));

const SCENARIOS = {
  normal: {
    usage: [
      "2026-12-01,合同审阅,assistant-pro,120000,18000",
      "2026-12-01,合同审阅,lite-1,500000,120000",
      "2026-12-01,知识库问答,lite-1,820000,260000",
    ].join("\n"),
    price: "assistant-pro,800,2700\nlite-1,150,600",
    budget: "1.00",
    warn: "80",
    check: false,
  },
  warn: {
    usage: [
      "2026-12-01,合同审阅,assistant-pro,120000,18000",
      "2026-12-01,合同审阅,lite-1,500000,120000",
      "2026-12-01,知识库问答,lite-1,820000,260000",
    ].join("\n"),
    price: "assistant-pro,800,2700\nlite-1,150,600",
    budget: "0.65",
    warn: "80",
    check: false,
  },
  over: {
    usage: [
      "2026-12-01,合同审阅,assistant-pro,120000,18000",
      "2026-12-01,合同审阅,lite-1,500000,120000",
      "2026-12-01,知识库问答,lite-1,820000,260000",
    ].join("\n"),
    price: "assistant-pro,800,2700\nlite-1,150,600",
    budget: "0.50",
    warn: "80",
    check: false,
  },
  allow: {
    usage: [
      "2026-12-01,合同审阅,assistant-pro,120000,18000",
      "2026-12-01,合同审阅,lite-1,500000,120000",
      "2026-12-01,知识库问答,lite-1,820000,260000",
      "2026-12-01,合同审阅,assistant-pro,60000,8192",
    ].join("\n"),
    price: "assistant-pro,800,2700\nlite-1,150,600",
    budget: "1.00",
    warn: "80",
    check: true,
  },
  block: {
    usage: [
      "2026-12-01,合同审阅,assistant-pro,120000,18000",
      "2026-12-01,合同审阅,lite-1,500000,120000",
      "2026-12-01,知识库问答,lite-1,820000,260000",
      "2026-12-01,合同审阅,assistant-pro,60000,8192",
    ].join("\n"),
    price: "assistant-pro,800,2700\nlite-1,150,600",
    budget: "0.60",
    warn: "80",
    check: true,
  },
};

let wasm = null;
let lastJson = "";
let debounceTimer = null;
let copyResetTimer = null;

function feed(field, text) {
  for (const ch of text) {
    wasm.usagecost_push_char(field, ch.codePointAt(0));
  }
}

function readOutput() {
  const length = wasm.usagecost_get_len();
  const bytes = new Uint8Array(length);
  for (let i = 0; i < length; i += 1) {
    bytes[i] = wasm.usagecost_get_byte(i);
  }
  return decoder.decode(bytes);
}

function yuanToMicro(raw) {
  const text = raw.trim();
  if (text === "") return "";
  if (!/^\d+(?:\.\d{1,6})?$/.test(text)) {
    throw new Error("预算格式有误：请输入非负的元金额，最多 6 位小数（例如 1.25）。");
  }
  const [whole, frac = ""] = text.split(".");
  const micro = BigInt(whole) * 1000000n + BigInt((frac + "000000").slice(0, 6));
  if (micro > MAX_BUDGET_MICRO) {
    throw new Error("预算超出支持范围（最多约 92.23 亿元）。");
  }
  return micro.toString();
}

function parseWarn(raw) {
  const text = raw.trim();
  if (!/^\d{1,3}$/.test(text) || Number(text) > 100) {
    throw new Error("预警线必须是 0 到 100 的整数百分比。");
  }
  return Number(text);
}

function friendlyError(message) {
  return message === "--check 必须提供预算微元（1 元 = 1000000 微元）"
    ? "勾选「调用前检查」后，请先填写预算（元）。"
    : message;
}

function setProgress(progressEl, fillEl, percent) {
  const clamped = Math.min(100, Math.max(0, Number.isFinite(percent) ? percent : 0));
  fillEl.style.width = `${clamped}%`;
  progressEl.setAttribute("aria-valuenow", String(Math.round(clamped * 10) / 10));
}

// 金额输出是内核给的 6 位小数定点字符串；用 BigInt 做差额，避免极端账单丢微元。
function exactMicro(yuan) {
  const [whole, frac = ""] = yuan.split(".");
  return BigInt(whole) * 1000000n + BigInt((frac + "000000").slice(0, 6));
}

function exactYuan(micro) {
  const negative = micro < 0n;
  const abs = negative ? -micro : micro;
  const frac = (abs % 1000000n).toString().padStart(6, "0");
  return `${negative ? "-" : ""}${abs / 1000000n}.${frac}`;
}

// Match the core's fmt_percent: one decimal, truncated rather than rounded.
function percentFromPermille(permille) {
  return `${permille / 10n}.${permille % 10n}%`;
}

function sharePermille(partMicro, totalMicro) {
  return totalMicro > 0n ? (partMicro * 1000n) / totalMicro : 0n;
}

function setInsight(tone, icon, kicker, title, detail) {
  els.insight.dataset.tone = tone;
  els["insight-icon"].textContent = icon;
  els["insight-kicker"].textContent = kicker;
  els["insight-title"].textContent = title;
  els["insight-detail"].textContent = detail;
}

function showError(message) {
  lastJson = "";
  els["results-body"].hidden = true;
  els["error-box"].textContent = message;
  els["error-box"].hidden = false;
  els["status-pill"].hidden = false;
  els["status-pill"].dataset.tone = "over";
  els["status-text"].textContent = "输入有误";
  els["result-mode"].textContent = "";
  els.copy.disabled = true;
  els["json-output"].textContent = "";
  els["compute-state"].textContent = "请修正输入后重试";
}

function showStatus(text, tone) {
  els["status-text"].textContent = text;
  els["status-pill"].dataset.tone = tone;
  els["status-pill"].hidden = false;
}

function renderRows(tbody, rows, totalMicro) {
  tbody.replaceChildren();
  if (!Array.isArray(rows) || rows.length === 0) {
    const tr = document.createElement("tr");
    tr.className = "empty-row";
    const td = document.createElement("td");
    td.colSpan = 3;
    td.textContent = "暂无数据";
    tr.append(td);
    tbody.append(tr);
    return;
  }
  for (const row of rows) {
    const tr = document.createElement("tr");

    const name = document.createElement("td");
    name.textContent = row.key === "" ? "（空）" : row.key;
    name.title = row.key;

    const amount = document.createElement("td");
    amount.className = "num";
    amount.textContent = `¥${row.amount_yuan}`;

    const shareCell = document.createElement("td");
    const shareWrap = document.createElement("div");
    shareWrap.className = "share-cell";
    const bar = document.createElement("span");
    bar.className = "share-bar";
    const fill = document.createElement("i");
    const permille = sharePermille(exactMicro(row.amount_yuan), totalMicro);
    const clampedPermille = permille > 1000n ? 1000n : permille < 0n ? 0n : permille;
    fill.style.width = `${Number(clampedPermille) / 10}%`;
    bar.append(fill);
    const shareNum = document.createElement("span");
    shareNum.className = "share-num";
    shareNum.textContent = percentFromPermille(permille);
    shareWrap.append(bar, shareNum);
    shareCell.append(shareWrap);

    tr.append(name, amount, shareCell);
    tbody.append(tr);
  }
}

function renderReport(data) {
  els["report-summary"].hidden = false;
  els["check-summary"].hidden = true;
  els["result-mode"].textContent = "已发生账单 · 算实际花费";

  const total = exactMicro(data.total_yuan);
  const budget = data.budget;
  els["total-yuan"].textContent = `¥${data.total_yuan}`;
  els["total-micro"].textContent = `${total} 微元 · ${data.records} 条记录`;
  els["report-records"].textContent = String(data.records);
  els["report-groups"].textContent = `${data.by_project.length} 个项目 · ${data.by_model.length} 个模型`;

  if (!budget) {
    els["budget-card"].dataset.tone = "neutral";
    els["budget-verdict"].textContent = "未设置";
    els["budget-used"].textContent = "—";
    els["budget-detail"].textContent = "未设置预算，仅核算成本。";
    setProgress(els["budget-progress"], els["budget-fill"], 0);
    setInsight(
      "info", "¥", "一句话结论 · 实际账单",
      `这批用量共花 ¥${data.total_yuan}`,
      `${data.records} 条记录已按单价算清。还没有填预算，所以只算花费，不判断是否超支。`,
    );
    showStatus("已核算", "info");
  } else {
    const isOver = budget.verdict === "over";
    const isWarn = budget.verdict === "warn";
    const tone = isOver ? "over" : isWarn ? "warn" : "normal";
    const limit = exactMicro(budget.limit_yuan);
    const remaining = limit - total;
    els["budget-card"].dataset.tone = tone;
    els["budget-verdict"].textContent = isOver ? "已超支" : isWarn ? "预警" : "预算内";
    const hasPercent = budget.used_percent !== null;
    els["budget-used"].textContent = hasPercent ? budget.used_percent : "预算为 0";
    const usedPercent = hasPercent ? Number.parseFloat(budget.used_percent) : isOver ? 100 : 0;
    setProgress(els["budget-progress"], els["budget-fill"], usedPercent);

    let detail = `预算 ¥${budget.limit_yuan} · 预警线 ${budget.warn_percent}%`;
    if (limit === 0n) {
      detail += " · 预算为 0 时不计占比";
    } else if (isOver) {
      detail += " · 已超出预算";
    } else if (isWarn) {
      detail += " · 已达预警线";
    }
    els["budget-detail"].textContent = detail;

    if (limit === 0n) {
      if (total > 0n) {
        setInsight(
          "over", "×", "一句话结论 · 实际账单",
          "已经超支，因为预算为 0",
          `这批用量共花 ¥${data.total_yuan}，但预算为 ¥0.000000；任何花费都会超支，因此不计算预算占比。`,
        );
        showStatus("已超支", "over");
      } else {
        setInsight(
          "info", "✓", "一句话结论 · 实际账单",
          "没有花费，也没有超支",
          "这批用量共花 ¥0.000000，预算为 ¥0.000000；预算为 0 时不计占比。",
        );
        showStatus(budget.verdict === "over" ? "已超支" : "已核算", budget.verdict === "over" ? "over" : "info");
      }
    } else if (isOver) {
      setInsight(
        "over", "×", "一句话结论 · 实际账单",
        `已经超支 ¥${exactYuan(-remaining)}`,
        `已花 ¥${data.total_yuan}，比预算 ¥${budget.limit_yuan} 多 ¥${exactYuan(-remaining)}；已用预算的 ${budget.used_percent}。`,
      );
      showStatus("已超支", "over");
    } else if (isWarn) {
      const title = remaining === 0n
        ? "预算刚好用完，已到预警线"
        : `已到预警线，还剩 ¥${exactYuan(remaining)}`;
      setInsight(
        "warn", "!", "一句话结论 · 实际账单",
        title,
        `已花 ¥${data.total_yuan}，占预算 ¥${budget.limit_yuan} 的 ${budget.used_percent}；已达 ${budget.warn_percent}% 预警线，但还未超支。`,
      );
      showStatus("达到预警线", "warn");
    } else {
      setInsight(
        "normal", "✓", "一句话结论 · 实际账单",
        remaining > 0n ? `预算充足，还剩 ¥${exactYuan(remaining)}` : "预算刚好用完，没有超支",
        `已花 ¥${data.total_yuan}，占预算 ¥${budget.limit_yuan} 的 ${budget.used_percent}；仍在预算内，尚未触发预警。`,
      );
      showStatus("预算内", "normal");
    }
  }

  renderRows(els["project-rows"], data.by_project, total);
  renderRows(els["model-rows"], data.by_model, total);
  els["compute-state"].textContent = `已按精确计费核算 ${data.records} 条记录`;
}

function renderCheck(data) {
  els["report-summary"].hidden = true;
  els["check-summary"].hidden = false;
  els["result-mode"].textContent = "调用前预测 · 按最坏情况估算";

  const blocked = data.decision === "block";
  const warning = Boolean(data.warning);
  const tone = blocked ? "over" : warning ? "warn" : "normal";
  const worst = exactMicro(data.worst_yuan);
  const limit = exactMicro(data.limit_yuan);
  const remaining = limit - worst;

  els["worst-yuan"].textContent = `¥${data.worst_yuan}`;
  els["worst-micro"].textContent = `${worst} 微元 · ${data.records} 条记录`;

  els["decision-card"].dataset.tone = tone;
  els["decision-badge"].textContent = blocked ? "拦停" : "放行";
  els["decision-title"].textContent = blocked ? "先别发这次调用" : "可以发起这次调用";
  if (remaining >= 0n) {
    els["decision-detail"].textContent = `距离预算上限还剩 ¥${exactYuan(remaining)}`;
  } else {
    els["decision-detail"].textContent = `超出预算上限 ¥${exactYuan(-remaining)}`;
  }

  els["check-budget-card"].dataset.tone = tone;
  const permille = limit > 0n ? sharePermille(worst, limit) : null;
  setProgress(
    els["check-progress"],
    els["check-fill"],
    permille !== null ? Number(permille) / 10 : worst > 0n ? 100 : 0,
  );
  const usedPercent = permille !== null
    ? percentFromPermille(permille)
    : worst > 0n ? "已超预算" : "0.0%";
  els["check-budget-percent"].textContent = usedPercent;

  let note;
  if (blocked) {
    note = "最坏花费已超出预算；请勿发起调用。";
  } else if (warning) {
    note = `最坏花费已达预警线 ${data.warn_percent}%（仍放行）。`;
  } else if (data.warn_percent === 0) {
    note = "未启用预警，仅按预算拦停。";
  } else {
    note = `最坏花费未达到预警线 ${data.warn_percent}%。`;
  }
  els["check-warning"].textContent = note;

  if (blocked) {
    setInsight(
      "over", "×", "一句话结论 · 调用前预测",
      "先别发起这次调用",
      `最坏可能花 ¥${data.worst_yuan}，占预算 ¥${data.limit_yuan} 的 ${usedPercent}；比预算多 ¥${exactYuan(-remaining)}。可以降低 max_tokens、换更便宜的模型，或提高预算后再试。`,
    );
    showStatus("拦停 · 最坏情况超预算", "over");
  } else if (warning) {
    setInsight(
      "warn", "!", "一句话结论 · 调用前预测",
      "可以发起，但预算已到预警线",
      `最坏情况下合计 ¥${data.worst_yuan}，占预算 ¥${data.limit_yuan} 的 ${usedPercent}；已达到 ${data.warn_percent}% 预警线，但还没有超预算。`,
    );
    showStatus("可放行 · 已达预警线", "warn");
  } else {
    const zeroBudget = limit === 0n;
    const exactBudget = remaining === 0n && limit > 0n;
    const title = zeroBudget
      ? "最坏花费为 ¥0.000000，可以发起"
      : exactBudget
        ? "最坏情况刚好用完预算，可以发起"
        : "可以放心发起这次调用";
    const badge = zeroBudget
      ? "可放行 · 零花费"
      : exactBudget ? "可放行 · 预算刚好用完" : "可放行 · 预算充足";
    setInsight(
      "normal", "✓", "一句话结论 · 调用前预测",
      title,
      `即使按最坏情况计费，全部记录合计 ¥${data.worst_yuan}，仍未超过预算 ¥${data.limit_yuan}，还剩 ¥${exactYuan(remaining)}。`,
    );
    showStatus(badge, "normal");
  }
  els["compute-state"].textContent = `已按最坏情况检查 ${data.records} 条记录`;
}

function runEngine() {
  if (!wasm) return;
  if (debounceTimer !== null) {
    clearTimeout(debounceTimer);
    debounceTimer = null;
  }

  let warnPercent;
  let budgetMicro;
  try {
    warnPercent = parseWarn(els.warn.value);
    budgetMicro = yuanToMicro(els.budget.value);
  } catch (error) {
    showError(error.message);
    return;
  }

  try {
    const checkMode = els.check.checked ? 1 : 0;
    wasm.usagecost_reset();
    feed(0, els.usage.value);
    feed(1, els.price.value);
    feed(2, budgetMicro);
    const code = wasm.usagecost_run(warnPercent, checkMode);
    const json = readOutput();
    let data;
    try {
      data = JSON.parse(json);
    } catch {
      showError("计算内核返回了无法解析的结果。");
      return;
    }
    if (code === 3 || Object.hasOwn(data, "error")) {
      showError(friendlyError(data.error || "输入有误，请检查用量记录和单价表。"));
      return;
    }

    lastJson = json;
    els["error-box"].hidden = true;
    els["error-box"].textContent = "";
    els["json-output"].textContent = json;
    els.copy.disabled = false;
    if (data.mode === "check") {
      renderCheck(data);
    } else {
      renderReport(data);
    }
    els["results-body"].hidden = false;
  } catch (error) {
    showError(`计算过程出现异常：${error.message}`);
  }
}

function scheduleRun() {
  if (!wasm) return;
  els["compute-state"].textContent = "等待输入…";
  if (debounceTimer !== null) clearTimeout(debounceTimer);
  debounceTimer = window.setTimeout(runEngine, 240);
}

function markPreset(name) {
  document.querySelectorAll("[data-preset]").forEach((button) => {
    button.setAttribute("aria-pressed", String(button.dataset.preset === name));
  });
}

function loadPreset(name) {
  const scenario = SCENARIOS[name];
  if (!scenario) return;
  els.usage.value = scenario.usage;
  els.price.value = scenario.price;
  els.budget.value = scenario.budget;
  els.warn.value = scenario.warn;
  els.check.checked = scenario.check;
  markPreset(name);
  runEngine();
}

async function copyJson() {
  if (!lastJson) return;
  let ok = false;
  try {
    if (navigator.clipboard && window.isSecureContext) {
      await navigator.clipboard.writeText(lastJson);
      ok = true;
    }
  } catch {
    ok = false;
  }
  if (!ok) {
    const helper = document.createElement("textarea");
    helper.value = lastJson;
    helper.setAttribute("readonly", "");
    helper.style.position = "fixed";
    helper.style.top = "0";
    helper.style.opacity = "0";
    document.body.append(helper);
    helper.select();
    try {
      ok = document.execCommand("copy");
    } catch {
      ok = false;
    }
    helper.remove();
  }
  if (copyResetTimer !== null) clearTimeout(copyResetTimer);
  els.copy.textContent = ok ? "已复制 ✓" : "复制失败，请展开 JSON 手动复制";
  copyResetTimer = window.setTimeout(() => {
    els.copy.textContent = "复制 JSON";
    copyResetTimer = null;
  }, 1800);
}

async function init() {
  try {
    const response = await fetch(WASM_URL, { cache: "no-store" });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    const bytes = await response.arrayBuffer();
    const { instance } = await WebAssembly.instantiate(bytes, {});
    wasm = instance.exports;
    for (const name of [
      "usagecost_reset", "usagecost_push_char", "usagecost_run",
      "usagecost_get_len", "usagecost_get_byte",
    ]) {
      if (typeof wasm[name] !== "function") {
        throw new Error(`缺少导出函数 ${name}`);
      }
    }
    els.run.disabled = false;
    els.run.textContent = "重新计算";
    loadPreset("normal");
  } catch (error) {
    els.run.textContent = "计算内核加载失败";
    showError(
      `无法加载 WebAssembly 计算内核（${error.message}）。请确认 usagecost.wasm 已随页面部署，并通过 HTTP 打开本页；本地可在仓库根目录运行 python -m http.server -d web 8000。`,
    );
  }
}

document.querySelectorAll("[data-preset]").forEach((button) => {
  button.addEventListener("click", () => loadPreset(button.dataset.preset));
});
[els.usage, els.price, els.budget, els.warn].forEach((input) => {
  input.addEventListener("input", () => {
    markPreset(null);
    scheduleRun();
  });
});
els.check.addEventListener("change", () => {
  markPreset(null);
  runEngine();
});
[els.usage, els.price].forEach((area) => {
  area.addEventListener("keydown", (event) => {
    if (event.key === "Enter" && (event.ctrlKey || event.metaKey)) {
      event.preventDefault();
      runEngine();
    }
  });
});
els.run.addEventListener("click", runEngine);
els.copy.addEventListener("click", copyJson);

init();
