"""Stop hook：檢查這一輪 Claude 給使用者看的文字是否以英文為主；是就擋下要求改用繁體中文。
範圍＝最後一則使用者訊息之後、所有 assistant 的 text 區塊（含工具呼叫之間的短訊息）。
判定：去掉程式碼區塊、行內 `code`、網址、路徑後，英文單字 >= 12 且 中文字數 < 英文單字數 → 以英文為主。
stop_hook_active（已被擋過一次）時不再擋，避免無限迴圈。任何錯誤一律放行（exit 0）。"""
import json, re, sys

def english_heavy(text):
    t = re.sub(r"```.*?```", " ", text, flags=re.S)
    t = re.sub(r"`[^`]*`", " ", t)
    t = re.sub(r"https?://\S+|[A-Za-z]:[\\/]\S*|(?:\.{0,2}/)?(?:[\w.-]+/)+[\w.-]+", " ", t)
    cjk = len(re.findall(r"[\u4e00-\u9fff]", t))
    words = len(re.findall(r"[A-Za-z]{2,}", t))
    return words >= 12 and cjk < words, cjk, words

def turn_texts(path):
    rows = [json.loads(l) for l in open(path, encoding="utf-8") if l.strip()]
    out = []
    for r in reversed(rows):
        msg = r.get("message") or {}
        c = msg.get("content")
        if r.get("type") == "user":
            is_tool_result = isinstance(c, list) and any(isinstance(b, dict) and b.get("type") == "tool_result" for b in c)
            if not is_tool_result and not r.get("isMeta"):
                break
        elif r.get("type") == "assistant" and isinstance(c, list):
            out += [b.get("text", "") for b in c if isinstance(b, dict) and b.get("type") == "text"]
    return out

def main():
    data = json.load(sys.stdin)
    if data.get("stop_hook_active"):
        return
    bad = [t for t in turn_texts(data["transcript_path"]) if english_heavy(t)[0]]
    if bad:
        print(json.dumps({"decision": "block", "reason":
            "這一輪有給使用者看的文字以英文為主（開頭：「" + bad[0].strip()[:60].replace("\n", " ") + "…」）。"
            "使用者規範要求一律用繁體中文回覆。請把這一輪的回覆內容用繁體中文完整重寫一次（不要只道歉）。"}))  # 預設 ensure_ascii=True：純 ASCII 輸出，避開 Windows cp950 亂碼

if __name__ == "__main__":
    try:
        main()
    except Exception:
        pass
