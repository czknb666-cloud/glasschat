import pathlib
import re

p = pathlib.Path("Sources/Features/ModelsView.swift")
text = p.read_text(encoding="utf-8")

pattern = re.compile(
    r"\.background\(LinearGradient\(colors: \[Palette\.violet, Palette\.violet\],\s*\n\s*startPoint: \.leading, endPoint: \.trailing\), in: Capsule\(\)\)"
)
new, n = pattern.subn(".background(Palette.violet, in: Capsule())", text)
p.write_text(new, encoding="utf-8")
print("replaced:", n)

rest = []
for f in pathlib.Path("Sources").rglob("*.swift"):
    for i, line in enumerate(f.read_text(encoding="utf-8").splitlines(), 1):
        if "LinearGradient" in line or "AngularGradient" in line:
            rest.append(f"{f.name}:{i}")
print("remaining gradients:", rest or "none")
