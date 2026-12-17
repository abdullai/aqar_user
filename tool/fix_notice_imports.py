import os

root = r"D:\aqar_user\lib"


def split_lines(text: str) -> list[str]:
    return text.splitlines(keepends=True)


def is_part(lines: list[str]) -> bool:
    for raw in lines[:20]:
        if raw.strip().startswith("part of "):
            return True
    return False


def last_import(lines: list[str]) -> int:
    last = -1
    for idx, raw in enumerate(lines[:250]):
        stripped = raw.strip()
        if stripped.startswith("import ") or stripped.startswith("export "):
            last = idx
    return last


def drop_duplicate(lines: list[str]) -> list[str]:
    if is_part(lines):
        if len(lines) > 120 and lines[0] == lines[120]:
            del lines[0]
        return lines
    last = last_import(lines)
    if last < 0:
        if len(lines) > 120 and lines[0] == lines[120]:
            del lines[0]
        return lines
    if last + 1 < len(lines):
        candidate = lines[last + 1]
        window = lines[last + 2 : last + 90]
        if candidate.strip() and candidate in window:
            del lines[last + 1]
    return lines


def insert_import(lines: list[str], eol: str) -> list[str]:
    if is_part(lines):
        return lines
    if any("app_notice.dart" in raw for raw in lines):
        return lines
    imp = "import 'package:aqar_user/widgets/app_notice.dart';" + eol
    last = last_import(lines)
    if last < 0:
        lines.insert(0, imp)
        return lines
    lines.insert(last + 1, imp)
    return lines


fixed = 0
for dirpath, _, filenames in os.walk(root):
    for name in filenames:
        if not name.endswith(".dart"):
            continue
        path = os.path.join(dirpath, name)
        if os.path.normpath(path).endswith(os.path.normpath(r"lib\widgets\app_notice.dart")):
            continue
        with open(path, "r", encoding="utf-8", newline="") as handle:
            original = handle.read()
        if "AppNotice." not in original or "app_notice.dart" in original:
            continue
        eol = "\r\n" if "\r\n" in original else "\n"
        lines = drop_duplicate(split_lines(original))
        lines = insert_import(lines, eol)
        updated = "".join(lines)
        if updated != original:
            with open(path, "w", encoding="utf-8", newline="") as handle:
                handle.write(updated)
            fixed += 1
            print(path)

print(f"fixed {fixed}")
