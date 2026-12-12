import pathlib

# 把「双色渐变」压成「单色填充」：形状和样式类型不变，只是不再是霓虹渐变。
# 这是去除 AI 味最小改动、最大效果的一步。
MAP = [
    ("[Palette.accent, Palette.violet]", "[Palette.accent, Palette.accent]"),
    ("[Palette.accent.opacity(0.9), Palette.violet.opacity(0.9)]", "[Palette.accent, Palette.accent]"),
    ("[Palette.violet, Palette.accent]", "[Palette.violet, Palette.violet]"),
    ("[tint, Palette.accent]", "[tint, tint]"),
    ("[tint, tint.opacity(0.75)]", "[tint, tint]"),
    ("[tint, Palette.accent, tint]", "[tint, tint, tint]"),
    ("[Palette.mint.opacity(0.35), Palette.mint.opacity(0.12)]", "[Palette.mint.opacity(0.20), Palette.mint.opacity(0.20)]"),
    ("[Palette.accent, Palette.violet],\n                                             startPoint: .leading, endPoint: .trailing",
     "[Palette.accent, Palette.accent],\n                                             startPoint: .leading, endPoint: .trailing"),
]

changed = 0
for p in pathlib.Path("Sources").rglob("*.swift"):
    text = p.read_text(encoding="utf-8")
    original = text
    for a, b in MAP:
        text = text.replace(a, b)
    if text != original:
        p.write_text(text, encoding="utf-8")
        changed += 1
        print("flattened:", p.name)

print("files changed:", changed)

# 复查
left = []
for p in pathlib.Path("Sources").rglob("*.swift"):
    for i, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1):
        if "Palette.violet" in line and "LinearGradient" in line:
            left.append(f"{p.name}:{i}")
print("剩余含 violet 的渐变:", left or "无")
