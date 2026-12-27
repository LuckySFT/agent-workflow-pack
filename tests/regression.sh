#!/bin/bash
# install.ps1 回歸測試（Git Bash）。用法：bash tests/regression.sh <powershell.exe|pwsh> <新的空目錄>
# 每列 PASS/FAIL；7.4 為已知例外（原檔尾沒換行，移除後多一個換行）。
PS=$1; B=$2; R="$(cd "$(dirname "$0")/.." && pwd)/install.ps1"
mkdir -p "$B"
run(){ $PS -NoProfile -ExecutionPolicy Bypass -File "$R" "$@" > "$B/last.txt" 2>&1; echo $?; }
tags(){ grep -o '^\[[^]]*\]' "$B/last.txt" | sort | uniq -c | tr '\n' ' '; }
ok(){ if [ "$1" = "$2" ]; then echo "PASS $3"; else echo "FAIL $3 (got $1 want $2)"; cat "$B/last.txt"; fi; }
mk(){ mkdir -p "$B/$1/.claude" "$B/$1/.codex"; }

mk e; ok $(run -HomeDir "$B/e" -Codex) 0 "1 empty install"
ok $(run -HomeDir "$B/e" -Codex) 0 "1 rerun rc"; ok "$(grep -cE '^\[(新增|附加|更新|取代)\]' "$B/last.txt")" 0 "1 rerun no changes"
ok $(run -HomeDir "$B/e" -Uninstall) 0 "1 uninstall"; ok "$(ls "$B/e/.claude/skills" | wc -l)" 0 "1 skills gone"

mk b; printf '\xef\xbb\xbf# 我的規則\r\n價格 $1 與 $& 測試\r\n' > "$B/b/.claude/CLAUDE.md"; cp "$B/b/.claude/CLAUDE.md" "$B/b.orig"
ok $(run -HomeDir "$B/b" -Codex) 0 "2 bom-crlf install"; ok $(run -HomeDir "$B/b" -Uninstall) 0 "2 uninstall"
cmp -s "$B/b.orig" "$B/b/.claude/CLAUDE.md"; ok $? 0 "2 byte-identical"

mk c; printf '\xa7\xda\xaa\xba\xb3W\xabh\r\n' > "$B/c/.claude/CLAUDE.md"; cp "$B/c/.claude/CLAUDE.md" "$B/c.orig"
ok $(run -HomeDir "$B/c") 1 "3 cp950 refused"; cmp -s "$B/c.orig" "$B/c/.claude/CLAUDE.md"; ok $? 0 "3 unchanged"; ok "$(ls "$B/c/.claude" | tr '\n' ' ')" "CLAUDE.md " "3 no skills written"

mk d; printf '\xff\xfem\x00\n\x00' > "$B/d/.claude/CLAUDE.md"; cp "$B/d/.claude/CLAUDE.md" "$B/d.orig"
ok $(run -HomeDir "$B/d") 1 "4 utf16 refused"; ok $(run -HomeDir "$B/d" -Uninstall) 0 "4 utf16 uninstall skips file"; cmp -s "$B/d.orig" "$B/d/.claude/CLAUDE.md"; ok $? 0 "4 unchanged"

mk m; printf 'note: marker is <!-- agent-workflow-pack:begin -->\nUSER-IMPORTANT\n' > "$B/m/.claude/CLAUDE.md"; cp "$B/m/.claude/CLAUDE.md" "$B/m.orig"
ok $(run -HomeDir "$B/m") 0 "5 inline mention install"; ok $(run -HomeDir "$B/m") 0 "5 rerun"; ok "$(grep -c USER-IMPORTANT "$B/m/.claude/CLAUDE.md")" 1 "5 user text kept"
ok $(run -HomeDir "$B/m" -Uninstall) 0 "5 uninstall"; cmp -s "$B/m.orig" "$B/m/.claude/CLAUDE.md"; ok $? 0 "5 byte-identical"

mk o; printf 'keep\n<!-- agent-workflow-pack:begin -->\nmine\n' > "$B/o/.claude/CLAUDE.md"; cp "$B/o/.claude/CLAUDE.md" "$B/o.orig"
ok $(run -HomeDir "$B/o") 1 "6 begin-only install refused"; ok $(run -HomeDir "$B/o" -Uninstall) 1 "6 begin-only uninstall refused"; cmp -s "$B/o.orig" "$B/o/.claude/CLAUDE.md"; ok $? 0 "6 unchanged"; ok "$(ls "$B/o/.claude" | tr '\n' ' ')" "CLAUDE.md " "6 no skills written"

i=0; for v in 'x\n\n\n' 'x  \r\n' '' 'x'; do i=$((i+1)); mk "v$i"; printf "$v" > "$B/v$i/.claude/CLAUDE.md"; cp "$B/v$i/.claude/CLAUDE.md" "$B/v$i.orig"
 ok $(run -HomeDir "$B/v$i") 0 "7.$i install"; ok $(run -HomeDir "$B/v$i" -Uninstall) 0 "7.$i uninstall"
 cmp -s "$B/v$i.orig" "$B/v$i/.claude/CLAUDE.md"; echo "  7.$i byte-identical=$([ $? = 0 ] && echo yes || echo "no: $(xxd -p "$B/v$i/.claude/CLAUDE.md")")"; done

mk mid; printf 'A\n' > "$B/mid/.claude/CLAUDE.md"; run -HomeDir "$B/mid" >/dev/null; printf 'B\n' >> "$B/mid/.claude/CLAUDE.md"
ok $(run -HomeDir "$B/mid") 0 "8 rerun with block in middle"; ok "$(tail -1 "$B/mid/.claude/CLAUDE.md")" B "8 trailing user text kept"
ok $(run -HomeDir "$B/mid" -Uninstall) 0 "8 uninstall"; ok "$(xxd -p "$B/mid/.claude/CLAUDE.md")" "410a420a" "8 result A\\nB\\n"

mk w; r=$(run -HomeDir "$B/w" -WhatIf); [ "$r" != 0 ]; ok $? 0 "9 -WhatIf rejected (rc=$r)"; ok "$(ls "$B/w/.claude" | wc -l)" 0 "9 nothing written"

mk u; mkdir -p "$B/u/.claude/skills/startup"; echo mine > "$B/u/.claude/skills/startup/SKILL.md"
ok $(run -HomeDir "$B/u" -Uninstall) 0 "10 uninstall foreign skill"; ok "$(cat "$B/u/.claude/skills/startup/SKILL.md")" mine "10 foreign skill kept"

mk ro; echo hi > "$B/ro/.claude/CLAUDE.md"; attrib +R "$(cygpath -w "$B/ro/.claude/CLAUDE.md")"
ok $(run -HomeDir "$B/ro") 1 "11 readonly refused"; ok "$(ls "$B/ro/.claude" | tr '\n' ' ')" "CLAUDE.md " "11 no skills written"; attrib -R "$(cygpath -w "$B/ro/.claude/CLAUDE.md")"

ok $(CLAUDE_CONFIG_DIR=X:/nowhere run -DryRun) 1 "12 CLAUDE_CONFIG_DIR detected"
ok $(CODEX_HOME=X:/nowhere run -DryRun -Codex) 1 "12 CODEX_HOME detected"

mk sp; printf 'A\n' > "$B/sp/.claude/CLAUDE.md"; run -HomeDir "$B/sp" >/dev/null
python -c "import sys;p=sys.argv[1];t=open(p,encoding='utf-8').read().replace('begin -->','begin --> ').replace('end -->','end -->\t');open(p,'w',encoding='utf-8').write(t)" "$(cygpath -w "$B/sp/.claude/CLAUDE.md")"
ok $(run -HomeDir "$B/sp") 0 "13 trailing-space markers rerun"; ok "$(grep -c 'agent-workflow-pack:begin' "$B/sp/.claude/CLAUDE.md")" 1 "13 no duplicate block"

mk lk; run -HomeDir "$B/lk" >/dev/null
F="$(cygpath -w "$B/lk/.claude/skills/writing-for-agents/SKILL.md")"
pwsh -NoProfile -Command "\$fs=[IO.File]::Open('$F','Open','Read','ReadWrite'); Start-Sleep 25; \$fs.Close()" & LP=$!; sleep 3
ok $(run -HomeDir "$B/lk" -Uninstall) 1 "14 locked uninstall fails"; ok "$(ls "$B/lk/.claude/skills/writing-for-agents" | wc -l)" 5 "14 locked skill dir intact"
wait $LP; ok $(run -HomeDir "$B/lk" -Uninstall) 0 "14 uninstall after unlock"; ok "$(ls "$B/lk/.claude/skills" | wc -l)" 0 "14 all skills gone"
ok $(CODEX_HOME="$USERPROFILE\.codex" CLAUDE_CONFIG_DIR="$USERPROFILE\.claude" run -DryRun -Codex) 0 "15 env vars pointing at defaults allowed"
