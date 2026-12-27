#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 3443476766
# ============================================================
#  usagecost - one-click demo for Linux / macOS / Git Bash
#  示例用豆包 doubao-seed-2.1-lite，单价取官方价
#  输入 0.80 元 / 百万 token、输出 2.70 元 / 百万 token
#  换算成本工具的单位：800 / 2700 微元每千 token
# ============================================================
cd "$(dirname "$0")" || exit 1

if ! command -v moon >/dev/null 2>&1; then
  echo "[ERROR] 未找到 moon 命令。请先安装 MoonBit 工具链：https://www.moonbitlang.com/download/"
  exit 1
fi

USAGE="2026-12-05,合同模板,doubao-seed-2.1-lite,1200,800;2026-12-05,客户回访,doubao-seed-2.1-lite,1500,600"
PRICE="doubao-seed-2.1-lite,800,2700"

bar() {
  echo "=========================================================="
}

bar; echo " 场景 1 - 单个项目、单个模型（不设预算）"; bar
moon run cmd/main -- "2026-12-05,合同模板,doubao-seed-2.1-lite,1200,800" "$PRICE"
echo

bar; echo " 场景 2 - 预算 10000，预警线 80% -> 正常"; bar
moon run cmd/main -- "$USAGE" "$PRICE" 10000 --warn 80
echo "[退出码] $?"
echo

bar; echo " 场景 3 - 同一份预算，预警线 50% -> 预警"; bar
moon run cmd/main -- "$USAGE" "$PRICE" 10000 --warn 50
echo "[退出码] $?"
echo

bar; echo " 场景 4 - 预算 5000，预警线 80% -> 超支"; bar
moon run cmd/main -- "$USAGE" "$PRICE" 5000 --warn 80
echo "[退出码] $?"
echo

bar; echo " 场景 5 - CSV 输出"; bar
moon run cmd/main -- "$USAGE" "$PRICE" --csv
echo

bar; echo " 场景 6 - 宽容输入（全角逗号、多余空格、末尾多余分号）"; bar
moon run cmd/main -- "2026-12-05， 合同模板 , doubao-seed-2.1-lite , 1200 , 800 ；" "doubao-seed-2.1-lite，800，2700" 10000
echo

bar; echo " 场景 7 - 调用前预算检查 --check：放行（退出码 0）与拦停（退出码 2）"; bar
moon run cmd/main -- --check "$USAGE;2026-12-06,合同模板,doubao-seed-2.1-lite,2000,800" "$PRICE" 10000
echo "[退出码] $?"
echo
moon run cmd/main -- --check "$USAGE;2026-12-06,合同模板,doubao-seed-2.1-lite,2000,2000" "$PRICE" 10000
echo "[退出码] $?"
echo

bar; echo " 场景 8 - 机器可读输出 --json（脚本/看板用）"; bar
moon run cmd/main -- "$USAGE" "$PRICE" 10000 --warn 50 --json
echo "[退出码] $?"
echo

bar; echo " 测试"; bar
moon test
