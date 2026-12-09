"""Replace the ONNX Swift package with a minimal local one.

Microsoft's CDN (download.onnxruntime.ai) now serves a certificate valid only
for *.azureedge.net, so both SwiftPM and CocoaPods fail to fetch the ONNX pod
archives. The main runtime is also published on GitHub, which still works.

This creates a tiny package with the same identity and product name that the
Flutter plugin already depends on, pointing at the GitHub-hosted 1.23.0 zip
(same checksum the upstream package declares), and repoints the plugin's
dependency at it.

Run after `flutter pub get` on the build host.
"""
from __future__ import annotations

import os
import re
import sys
from pathlib import Path

URL = "https://github.com/masicai/onnxruntime-swift-package-manager"
ZIP = ("https://github.com/masicai/onnxruntime-swift-package-manager/"
       "releases/download/1.23.1/onnxruntime-libs-1.23.0.zip")
CHECKSUM = "4bd86356e2d5aab1b8ece609bb9caa63161a6d79d21244da007f9fda6830ff3b"
IDENTITY = "onnxruntime-swift-package-manager"

MINIMAL = f'''// swift-tools-version: 5.9
import PackageDescription

// Minimal stand-in for masicai/onnxruntime-swift-package-manager.
// It exposes only the runtime product the Flutter plugin uses; the extensions
// binary target is intentionally absent because its CDN is unreachable.
let package = Package(
  name: "{IDENTITY}",
  platforms: [.iOS("15.1")],
  products: [
    .library(name: "onnxruntime", targets: ["onnxruntime"])
  ],
  targets: [
    .binaryTarget(
      name: "onnxruntime",
      url: "{ZIP}",
      checksum: "{CHECKSUM}")
  ]
)
'''


def find_plugin() -> Path | None:
    cache = os.environ.get("PUB_CACHE") or str(Path.home() / ".pub-cache")
    root = Path(cache) / "git"
    if not root.exists():
        return None
    for path in root.rglob("Package.swift"):
        try:
            text = path.read_text()
        except OSError:
            continue
        if URL in text and "flutter_onnxruntime" in text:
            return path
    return None


def main() -> int:
    plugin = find_plugin()
    if plugin is None:
        raise SystemExit("flutter_onnxruntime Package.swift not found in pub cache")

    shim = plugin.parent / IDENTITY
    shim.mkdir(exist_ok=True)
    (shim / "Package.swift").write_text(MINIMAL)

    text = plugin.read_text()
    text = re.sub(
        r'\.package\(url: "' + re.escape(URL) + r'",\s*exact: "[0-9.]+"\)',
        f'.package(path: "{IDENTITY}")',
        text,
    )
    if f'.package(path: "{IDENTITY}")' not in text:
        raise SystemExit("could not repoint the dependency")
    plugin.write_text(text)
    print("plugin:", plugin)
    print("shim:", shim)
    return 0


if __name__ == "__main__":
    sys.exit(main())
