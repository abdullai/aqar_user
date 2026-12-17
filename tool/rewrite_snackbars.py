import os
import re

root = r"D:\aqar_user\lib"
import_line = "import 'package:aqar_user/widgets/app_notice.dart';\n"
skip = {
    os.path.normpath(r"D:\aqar_user\lib\widgets\app_notice.dart"),
}


def replace_of_calls(text: str) -> tuple[str, bool]:
    needles = ("ScaffoldMessenger.of(", "ScaffoldMessenger.maybeOf(")
    out = []
    i = 0
    changed = False
    while i < len(text):
        positions = [(text.find(n, i), n) for n in needles]
        positions = [(p, n) for p, n in positions if p >= 0]
        if not positions:
            out.append(text[i:])
            break
        j, needle = min(positions, key=lambda item: item[0])
        out.append(text[i:j])
        k = j + len(needle)
        depth = 1
        arg_start = k
        while k < len(text) and depth:
            ch = text[k]
            if ch == "(":
                depth += 1
            elif ch == ")":
                depth -= 1
            k += 1
        if depth != 0:
            out.append(text[j:j + 1])
            i = j + 1
            continue
        arg = text[arg_start : k - 1]
        rest = text[k:]
        maybe = needle.endswith("maybeOf(")
        pattern = r"\s*\?\.showSnackBar\(" if maybe else r"\s*\.showSnackBar\("
        m = re.match(pattern, rest)
        if not m:
            out.append(text[j:k])
            i = k
            continue
        out.append(f"AppNotice.offer({arg}, ")
        i = k + m.end()
        changed = True
    return "".join(out), changed


def replace_messenger_calls(text: str) -> tuple[str, bool]:
    updated, n = re.subn(
        r"\bmessenger\.showSnackBar\(",
        "AppNotice.offer(context, ",
        text,
    )
    return updated, n > 0


def ensure_import(text: str) -> str:
    if "app_notice.dart" in text:
        return text
    eol = "\r\n" if "\r\n" in text else "\n"
    line = "import 'package:aqar_user/widgets/app_notice.dart';" + eol
    lines = text.splitlines(keepends=True)
    last = -1
    started = False
    for idx, line in enumerate(lines[:120]):
        stripped = line.strip()
        if stripped.startswith("import ") or stripped.startswith("export "):
            last = idx
            started = True
            continue
        if not started:
            continue
        if stripped == "" or stripped.startswith("//") or stripped.startswith("///"):
            continue
        break
    if last < 0:
        return line + text
    lines.insert(last + 1, line)
    return "".join(lines)


changed_files = []
for dirpath, _, filenames in os.walk(root):
    for name in filenames:
        if not name.endswith(".dart"):
            continue
        path = os.path.normpath(os.path.join(dirpath, name))
        if path in skip:
            continue
        with open(path, "r", encoding="utf-8", newline="") as handle:
            original = handle.read()
        updated, c1 = replace_of_calls(original)
        updated, c2 = replace_messenger_calls(updated)
        if not (c1 or c2):
            continue
        updated = ensure_import(updated)
        if updated != original:
            with open(path, "w", encoding="utf-8", newline="") as handle:
                handle.write(updated)
            changed_files.append(path)

print(f"updated {len(changed_files)} files")
for path in changed_files:
    print(path)
