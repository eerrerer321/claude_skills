"""把 zh_reply_check.py 註冊成 Claude Code 的 Stop hook；已註冊就不動。
用法：python register_hook.py <settings.json 路徑> <hook 腳本路徑>
有改設定時，會先把原檔備份成 settings.json.bak-<時間>。"""
import json, os, shutil, sys, time

settings, script = sys.argv[1], sys.argv[2]
cmd = f'python "{script}"'
data = {}
if os.path.exists(settings):
    with open(settings, encoding="utf-8") as f:
        data = json.load(f)

stop = data.setdefault("hooks", {}).setdefault("Stop", [])
if any("zh_reply_check.py" in h.get("command", "") for g in stop for h in g.get("hooks", [])):
    print("Stop hook 已經註冊過，設定檔不用改")
    sys.exit(0)

stop.append({"hooks": [{"type": "command", "command": cmd, "timeout": 15}]})
if os.path.exists(settings):
    bak = settings + ".bak-" + time.strftime("%Y%m%d-%H%M%S")
    shutil.copy2(settings, bak)
    print("已備份設定：" + bak)
with open(settings, "w", encoding="utf-8") as f:
    json.dump(data, f, ensure_ascii=False, indent=2)
    f.write("\n")
print("已註冊 Stop hook：" + cmd)
