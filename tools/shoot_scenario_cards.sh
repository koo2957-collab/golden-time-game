#!/bin/bash
# 훈련 고르기 카드 외관 사진 전부 다시 찍기 (개발용 시나리오 빼고). 사용: bash tools/shoot_scenario_cards.sh [Godot 경로]
cd "$(dirname "$0")/.."
G="${1:-/c/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe}"
for f in data/scenarios/*.json; do
  id=$(basename "$f" .json)
  case "$id" in dev_*) continue;; esac
  timeout 240 "$G" --path . -s res://tools/shoot_scenario_cards.gd -- "$id" 2>&1 | grep -E "외관 사진|SCRIPT ERROR" | head -3
done
echo "=== 끝"
