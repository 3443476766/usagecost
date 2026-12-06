#!/bin/sh
# ============================================================
#  usagecost - one-click demo for Linux / macOS / Git Bash
# ============================================================
cd "$(dirname "$0")" || exit 1

if ! command -v moon >/dev/null 2>&1; then
  echo "[ERROR] 未找到 moon 命令。请先安装 MoonBit 工具链：https://www.moonbitlang.com/download/"
  exit 1
fi

USAGE="2026-12-01,alpha,gpt-4o-mini,1000,500;2026-12-01,beta,deepseek-flash,2000,1000"
PRICE="gpt-4o-mini,150,600;deepseek-flash,28,42"

bar() {
  echo "=========================================================="
}

bar; echo " 场景 1 - 单个项目、单个模型（不设预算）"; bar
moon run cmd/main -- "2026-12-01,alpha,gpt-4o-mini,1000,500" "gpt-4o-mini,150,600"
echo

bar; echo " 场景 2 - 预算 1000，预警线 80% -> 正常"; bar
moon run cmd/main -- "$USAGE" "$PRICE" 1000 --warn 80
echo "[退出码] $?"
echo

bar; echo " 场景 3 - 同一份预算，预警线 50% -> 预警"; bar
moon run cmd/main -- "$USAGE" "$PRICE" 1000 --warn 50
echo "[退出码] $?"
echo

bar; echo " 场景 4 - 预算 500，预警线 80% -> 超支"; bar
moon run cmd/main -- "$USAGE" "$PRICE" 500 --warn 80
echo "[退出码] $?"
echo

bar; echo " 场景 5 - CSV 输出"; bar
moon run cmd/main -- "2026-12-01,alpha,gpt-4o-mini,1000,500;2026-12-02,alpha,deepseek-flash,2000,1000" "$PRICE" --csv
echo

bar; echo " 场景 6 - 宽容输入（多余空格、末尾多余分号）"; bar
moon run cmd/main -- "2026-12-01, alpha , gpt-4o-mini , 1000 , 500 ;" "gpt-4o-mini,150,600" 1000
echo

bar; echo " 测试"; bar
moon test
