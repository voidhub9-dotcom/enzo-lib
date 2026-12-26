"""Bundles the library, both managers and Example.lua into one paste-and-run file."""
import pathlib
import re
import sys

root = pathlib.Path(__file__).resolve().parent
out = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else root / "dist" / "VoidHubMenu_demo.lua")


def read(name):
    return (root / name).read_text(encoding="utf-8").replace("\r\n", "\n")


example = read("Example.lua")
modules = {
    "Library": "LibraryV2.lua.txt",
    "ThemeManager": "addons/ThemeManager.lua",
    "ConfigManager": "addons/ConfigManager.lua",
}
parts = []
for variable, path in modules.items():
    parts.append(f"local {variable} = (function()\n{read(path)}\nend)()\n")
    example, count = re.subn(rf"^local {variable} = loadstring.*\n", "", example, flags=re.M)
    assert count == 1, variable
example = re.sub(r"^local Base = .*\n", "", example, flags=re.M)

out.parent.mkdir(parents=True, exist_ok=True)
out.write_text("\n".join(parts) + "\n" + example, encoding="utf-8")
print(out)
