"""把 DSH 的会话 JSONL 导出成可读的 Markdown。

用法: python export_session.py <session.jsonl> <out.md>
只导出 user / assistant 文本，tool 调用折叠成一行摘要。
"""
import json
import sys
from datetime import datetime, timezone


def text_of(content):
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        parts = []
        for c in content:
            if isinstance(c, dict) and c.get("type") == "text":
                parts.append(c.get("text", ""))
            elif isinstance(c, str):
                parts.append(c)
        return "\n".join(p for p in parts if p)
    if isinstance(content, dict):
        return content.get("text", "")
    return ""


def main():
    src, dst = sys.argv[1], sys.argv[2]
    records = []
    with open(src, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            try:
                records.append(json.loads(line))
            except Exception:
                continue

    session_id, cwd = "?", "?"
    for r in records:
        if r.get("type") == "session":
            session_id = r.get("id", "?")
            cwd = r.get("cwd", "?")

    users = assistants = tools = 0
    out = []
    out.append("# 会话记录导出\n")
    out.append(f"- 会话 ID: `{session_id}`")
    out.append(f"- 工作目录: `{cwd}`")
    out.append(f"- 导出时间: {datetime.now(timezone.utc).astimezone().strftime('%Y-%m-%d %H:%M:%S')}")
    out.append("")

    for r in records:
        t = r.get("type")

        if t == "user/message":
            msg = text_of(r.get("data", {}).get("content"))
            msg = msg.strip()
            if not msg:
                continue
            users += 1
            out.append(f"## 用户\n\n{msg}\n")

        elif t == "assistant/message":
            data = r.get("data", {})
            msg = text_of(data.get("content") or data.get("message", {}).get("content"))
            msg = msg.strip()
            if not msg:
                continue
            assistants += 1
            out.append(f"## 助手\n\n{msg}\n")

        elif t == "tool/call":
            tools += 1
            data = r.get("data", {})
            name = data.get("name") or data.get("tool") or "tool"
            out.append(f"> 🔧 `{name}`\n")

    out.insert(3, f"- 统计: 用户 {users} 条 / 助手 {assistants} 条 / 工具调用 {tools} 次\n")

    with open(dst, "w", encoding="utf-8") as f:
        f.write("\n".join(out))

    print(f"exported to {dst}: users={users} assistants={assistants} tools={tools}")


if __name__ == "__main__":
    main()
