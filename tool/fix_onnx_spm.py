"""Remove the dead onnxruntime_extensions binary target from the ONNX Swift
package the Flutter plugin depends on, and point that dependency at the local
checkout. Microsoft's CDN for that archive now serves an invalid certificate
and returns 404, while the plugin never uses the extensions product.

Run on the macOS CI runner after `flutter pub get`.
"""
from __future__ import annotations

import os
import re
import subprocess
import sys
from pathlib import Path

URL = "https://github.com/masicai/onnxruntime-swift-package-manager"
TAG = "1.23.1"


def find_package_swift() -> Path | None:
    cache = os.environ.get("PUB_CACHE") or str(Path.home() / ".pub-cache")
    root = Path(cache) / "git"
    if not root.exists():
        return None
    for path in root.rglob("Package.swift"):
        try:
            text = path.read_text()
        except OSError:
            continue
        if URL in text:
            return path
    return None


def strip_extensions(package: Path) -> bool:
    """Remove the whole `if let ext_pod_archive_path ... else {...}` statement."""
    text = package.read_text()
    if "download.onnxruntime.ai" not in text:
        return True
    start = text.index("if let ext_pod_archive_path")
    else_at = text.index("} else {", start)
    i = text.index("{", else_at + 2)
    depth = 0
    end = None
    while i < len(text):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                end = i + 1
                break
        i += 1
    if end is None:
        raise SystemExit("could not locate the extensions block end")
    package.write_text(text[:start] + text[end:])
    remaining = package.read_text()
    return ("download.onnxruntime.ai" not in remaining and
            'Target.binaryTarget(name: "onnxruntime_extensions"' not in remaining)


def main() -> int:
    plugin = find_package_swift()
    if plugin is None:
        raise SystemExit("plugin Package.swift not found in the pub cache")
    local = plugin.parent / "onnxruntime-swift-package-manager"
    if not (local / "Package.swift").exists():
        subprocess.run(
            ["git", "clone", "--depth", "1", "--branch", TAG, URL, str(local)],
            check=True,
        )
    if not strip_extensions(local / "Package.swift"):
        raise SystemExit("extensions target still present after rewrite")

    text = plugin.read_text()
    text = re.sub(
        r'\.package\(url: "' + re.escape(URL) + r'",\s*exact: "[0-9.]+"\)',
        '.package(path: "onnxruntime-swift-package-manager")',
        text,
    )
    plugin.write_text(text)
    print("patched", plugin)
    print("local package", local)
    return 0


if __name__ == "__main__":
    sys.exit(main())
