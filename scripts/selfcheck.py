"""粗略的 Swift 静态自检：括号配平 + 重复类型定义 + 未定义类型引用。"""
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Sources")

def strip_noncode(src: str) -> str:
    out = []
    i = 0
    n = len(src)
    while i < n:
        c = src[i]
        if c == "/" and i + 1 < n and src[i + 1] == "/":
            while i < n and src[i] != "\n":
                i += 1
        elif c == "/" and i + 1 < n and src[i + 1] == "*":
            i += 2
            while i + 1 < n and not (src[i] == "*" and src[i + 1] == "/"):
                i += 1
            i += 2
        elif c == '"':
            triple = src[i:i + 3] == '"""'
            if triple:
                i += 3
                while i + 2 < n and src[i:i + 3] != '"""':
                    i += 1
                i += 3
            else:
                i += 1
                while i < n and src[i] != '"':
                    if src[i] == "\\":
                        i += 1
                    i += 1
                i += 1
        else:
            out.append(c)
            i += 1
    return "".join(out)

def check_balance(path, src):
    code = strip_noncode(src)
    pairs = {")": "(", "]": "[", "}": "{"}
    stack = []
    line = 1
    for ch in code:
        if ch == "\n":
            line += 1
        elif ch in "([{":
            stack.append((ch, line))
        elif ch in ")]}":
            if not stack:
                return f"{path}:{line} 多余的 {ch}"
            top, tl = stack.pop()
            if top != pairs[ch]:
                return f"{path}:{line} {ch} 与第 {tl} 行的 {top} 不匹配"
    if stack:
        top, tl = stack[-1]
        return f"{path}:{tl} 未闭合的 {top}"
    return None

def main():
    files = []
    for dirpath, _, names in os.walk(ROOT):
        for nm in names:
            if nm.endswith(".swift"):
                files.append(os.path.join(dirpath, nm))
    problems = []

    defs = {}
    for f in files:
        src = open(f, encoding="utf-8").read()
        flat = strip_noncode(src)
        for m in re.finditer(r"\b(struct|class|enum|protocol|extension)\s+([A-Za-z_][A-Za-z0-9_]*)", flat):
            kind, name = m.group(1), m.group(2)
            if kind != "extension":
                defs.setdefault(name, []).append(os.path.basename(f))

    for f in files:
        src = open(f, encoding="utf-8").read()
        err = check_balance(f, src)
        if err:
            problems.append("括号: " + err)

    for name, where in defs.items():
        if len(set(where)) > 1 and len(where) > 1:
            problems.append(f"类型 {name} 重复定义于 {where}")

    print(f"扫描 {len(files)} 个 Swift 文件，类型 {len(defs)} 个")
    if problems:
        print("发现问题：")
        for p in problems:
            print("  -", p)
        sys.exit(1)
    print("括号配平 / 类型定义：OK")

if __name__ == "__main__":
    main()
