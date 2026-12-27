#!/usr/bin/env bash
# check-cp950.sh — 檢查一個 UTF-8 檔案能否無損轉回 CP950（Big5）
#
# 用法：bash check-cp950.sh <utf8檔案>
# 結果：
#   exit 0 = 全部可編碼，可以安全轉回 CP950
#   exit 1 = 有不可編碼字元，逐行列出行號與確切字元
#   exit 2 = 檔案有 UTF-8 BOM，必須先移除
#
# 為什麼需要這支：iconv 轉不回去時只會說 "cannot convert"，
# 不會告訴你是「哪一行的哪個字」。這支負責定位。

set -uo pipefail

# 必要：Git Bash 預設 LANG 為空，grep -o . 會按「位元組」切，中文會碎成亂碼。
# 設成 C.UTF-8 才會按「字元」切。iconv 有明確 -f/-t，不受影響。
export LC_ALL=C.UTF-8

f="${1:-}"
if [ -z "$f" ] || [ ! -f "$f" ]; then
  echo "用法：bash check-cp950.sh <utf8檔案>" >&2
  exit 64
fi

# --- BOM 檢查（必須先做，BOM 會讓整個轉換直接失敗）---
if [ "$(head -c 3 "$f" | xxd -p)" = "efbbbf" ]; then
  echo "✗ 檔案開頭有 UTF-8 BOM，轉回 CP950 會失敗"
  echo "  移除：sed -i '1s/^\xEF\xBB\xBF//' \"$f\""
  exit 2
fi

# --- 逐行檢查 ---
bad=0
lineno=0
while IFS= read -r line || [ -n "$line" ]; do
  lineno=$((lineno + 1))
  # 去掉行尾 CR 再檢查，避免 CR 影響輸出可讀性
  clean="${line%$'\r'}"
  if ! printf '%s' "$clean" | iconv -f UTF-8 -t CP950 >/dev/null 2>&1; then
    bad=1
    # 逐字定位，找出確切是哪些字元不能編碼
    offenders=""
    while IFS= read -r ch; do
      [ -z "$ch" ] && continue
      if ! printf '%s' "$ch" | iconv -f UTF-8 -t CP950 >/dev/null 2>&1; then
        case "$offenders" in
          *"$ch"*) ;;                    # 已收錄過就不重複列
          *) offenders="${offenders}${ch} " ;;
        esac
      fi
    done < <(printf '%s' "$clean" | grep -o .)
    printf '✗ 第 %d 行：%s\n' "$lineno" "$clean"
    printf '   不可編碼字元：%s\n' "$offenders"
  fi
done < "$f"

if [ "$bad" -eq 0 ]; then
  echo "✓ 全部字元皆可編碼為 CP950（$lineno 行）"
  exit 0
fi

cat <<'EOF'

常見不可編碼字元與替代方案：
  简体字      → 改用正體字（这→這、样→樣、别→別）
  ✅ ❌ ⚠️    → 改用文字：[OK] [FAIL] [注意]
  ① ② ③      → 改用 (1) (2) (3)
  ぁ ア（假名）→ 不要用
其實可以用的（實測通過）：— … ～ 、 「 」 Ω 全形標點
EOF
exit 1
