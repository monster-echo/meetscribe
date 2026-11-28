#!/usr/bin/env python3
"""MeetScribe 工程静态自检（不依赖 DevEco SDK）。

检查：
1. 所有 .json / .json5 可解析（JSON5 只做注释与尾逗号剥离）；
2. $r('app.media|color|string.*') 引用的资源存在；
3. 本地相对 import 指向的 .ets 文件存在，且被导入的符号有 export；
4. .ets 的括号/花括号/方括号平衡（忽略字符串与注释）；
5. 页面引用的 AppStore 成员存在；
6. 关键文件齐全。
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ET = ROOT / "entry" / "src" / "main" / "ets"
RES = ROOT / "entry" / "src" / "main" / "resources"
ERRORS: list[str] = []


def load_json5(path: Path):
    text = path.read_text(encoding="utf-8")
    text = re.sub(r"(?<!:)//.*", "", text)
    text = re.sub(r",\s*([}\]])", r"\1", text)
    return json.loads(text)


def check_json() -> None:
    for path in list(ROOT.rglob("*.json")) + list(ROOT.rglob("*.json5")):
        if "oh_modules" in path.parts or "build" in path.parts:
            continue
        try:
            load_json5(path)
        except Exception as exc:  # noqa: BLE001
            ERRORS.append(f"JSON 解析失败 {path.relative_to(ROOT)}: {exc}")


def check_resources() -> None:
    media = {p.stem for p in RES.rglob("*") if p.suffix in (".png", ".svg", ".json")}
    colors: set[str] = set()
    strings: set[str] = set()
    for path in RES.rglob("color.json"):
        colors.update(item["name"] for item in json.loads(path.read_text())["color"])
    for path in RES.rglob("string.json"):
        strings.update(item["name"] for item in json.loads(path.read_text())["string"])
    for path in ET.rglob("*.ets"):
        text = path.read_text(encoding="utf-8")
        for kind, name in re.findall(r"\$r\('app\.(media|color|string)\.([^']+)'\)", text):
            if kind == "media" and name not in media:
                ERRORS.append(f"{path.relative_to(ROOT)}: 缺少 media/{name}")
            if kind == "color" and name not in colors:
                ERRORS.append(f"{path.relative_to(ROOT)}: 缺少 color/{name}")
            if kind == "string" and name not in strings:
                ERRORS.append(f"{path.relative_to(ROOT)}: 缺少 string/{name}")


def strip_code(text: str) -> str:
    out: list[str] = []
    i = 0
    n = len(text)
    mode = None
    while i < n:
        ch = text[i]
        if mode == "line":
            if ch == "\n":
                mode = None
                out.append("\n")
            else:
                out.append(" ")
            i += 1
        elif mode == "block":
            if ch == "*" and i + 1 < n and text[i + 1] == "/":
                mode = None
                out.extend("  ")
                i += 2
            else:
                out.append("\n" if ch == "\n" else " ")
                i += 1
        elif mode in ("'", '"', "`"):
            if ch == "\\":
                out.extend("  ")
                i += 2
            elif ch == mode:
                mode = None
                out.append(" ")
                i += 1
            else:
                out.append(" ")
                i += 1
        elif ch == "/" and i + 1 < n and text[i + 1] == "/":
            mode = "line"
            out.extend("  ")
            i += 2
        elif ch == "/" and i + 1 < n and text[i + 1] == "*":
            mode = "block"
            out.extend("  ")
            i += 2
        elif ch in "'\"`":
            mode = ch
            out.append(" ")
            i += 1
        else:
            out.append(ch)
            i += 1
    return "".join(out)


def check_balance() -> None:
    pairs = {")": "(", "]": "[", "}": "{"}
    for path in ET.rglob("*.ets"):
        text = strip_code(path.read_text(encoding="utf-8"))
        stack: list[tuple[str, int]] = []
        line = 1
        for ch in text:
            if ch == "\n":
                line += 1
            elif ch in "([{":
                stack.append((ch, line))
            elif ch in ")]}":
                if not stack or stack[-1][0] != pairs[ch]:
                    ERRORS.append(f"{path.relative_to(ROOT)}:{line}: 括号不匹配 {ch}")
                    break
                stack.pop()
        else:
            if stack:
                ERRORS.append(f"{path.relative_to(ROOT)}: 未闭合 {stack[-1]}")


def collect_exports() -> dict[Path, set[str]]:
    exports: dict[Path, set[str]] = {}
    pattern = re.compile(
        r"export\s+(?:default\s+)?(?:class|struct|interface|type|enum|function|const|let)\s+(\w+)"
    )
    for path in ET.rglob("*.ets"):
        exports[path.resolve()] = set(pattern.findall(path.read_text(encoding="utf-8")))
    return exports


def check_imports() -> None:
    exports = collect_exports()
    for path in ET.rglob("*.ets"):
        text = path.read_text(encoding="utf-8")
        for match in re.finditer(r"import\s*\{([^}]+)\}\s*from\s*'(\.[^']+)'", text, re.S):
            names = [item.strip().split(" as ")[0].strip() for item in match.group(1).split(",") if item.strip()]
            target = (path.parent / match.group(2)).resolve().with_suffix(".ets")
            if not target.exists():
                ERRORS.append(f"{path.relative_to(ROOT)}: import 文件不存在 {match.group(2)}")
                continue
            exported = exports.get(target, set())
            for name in names:
                if name not in exported:
                    ERRORS.append(f"{path.relative_to(ROOT)}: {target.name} 未导出 {name}")


def check_store_refs() -> None:
    store_path = ET / "services" / "AppStore.ets"
    text = store_path.read_text(encoding="utf-8")
    members: set[str] = set()
    for pattern in (
        r"@Trace\s+(\w+)\s*:",
        r"get\s+(\w+)\s*\(",
        r"^\s{2}(?:async\s+)?(\w+)\s*\([^)]*\)\s*:",
        r"^\s{2}(?:async\s+)?(\w+)\s*\([^)]*\)\s*\{",
    ):
        members.update(re.findall(pattern, text, re.M))
    members -= {"if", "for", "while", "switch", "catch", "constructor", "return"}
    known = {"store"}
    for path in list((ET / "components").rglob("*.ets")) + list((ET / "pages").rglob("*.ets")):
        content = path.read_text(encoding="utf-8")
        for member in re.findall(r"(?:this\.)?store\.(\w+)", content):
            if member not in members and member not in known:
                ERRORS.append(f"{path.relative_to(ROOT)}: AppStore 无成员 {member}")


def check_required() -> None:
    required = [
        "AppScope/app.json5",
        "build-profile.json5",
        "hvigorfile.ts",
        "oh-package.json5",
        "entry/build-profile.json5",
        "entry/src/main/module.json5",
        "entry/src/main/ets/pages/Index.ets",
        "entry/src/main/ets/services/AppStore.ets",
        "entry/src/main/resources/base/profile/main_pages.json",
        "entry/src/main/resources/rawfile/legal/privacy.md",
        "entry/src/main/resources/rawfile/legal/terms.md",
    ]
    for rel in required:
        if not (ROOT / rel).exists():
            ERRORS.append(f"缺少关键文件 {rel}")


def main() -> int:
    check_json()
    check_resources()
    check_balance()
    check_imports()
    check_store_refs()
    check_required()
    ets_files = list(ET.rglob("*.ets"))
    lines = sum(len(p.read_text(encoding="utf-8").splitlines()) for p in ets_files)
    print(f"检查 {len(ets_files)} 个 .ets / {lines} 行，资源目录 {RES}")
    if ERRORS:
        print(f"\n发现 {len(ERRORS)} 个问题：")
        for item in ERRORS:
            print(" -", item)
        return 1
    print("结论：PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
