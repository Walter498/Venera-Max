#!/bin/bash
# Build a self-signable IPA on a Mac; no GitHub token is required.
set -euo pipefail
cd "$(dirname "$0")/.."
for tool in flutter xcrun python3 zip; do
  command -v "$tool" >/dev/null || { echo "Missing build tool: $tool" >&2; exit 1; }
done
SDK="$(xcrun --sdk iphoneos --show-sdk-version)"
if (( ${SDK%%.*} < 26 )); then
  echo 'Select Xcode 26+ with xcode-select (or set DEVELOPER_DIR) before building.' >&2
  exit 1
fi
flutter pub get
python3 tool/fix_onnx_spm.py
flutter config --enable-swift-package-manager
CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY='' \
  flutter build ios --release --no-codesign
VERSION="$(python3 -c 'import re; print(re.search(r"^version: (.+)$", open("pubspec.yaml").read(), re.M)[1])')"
ROOT="$PWD"
STAGE="$(mktemp -d "${TMPDIR:-/tmp}/venera-ipa.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/Payload" "$ROOT/out"
cp -R build/ios/iphoneos/Runner.app "$STAGE/Payload/Runner.app"
(cd "$STAGE" && zip -qry "$ROOT/out/VeneraX-ios-$VERSION.ipa" Payload)
(cd out && shasum -a 256 "VeneraX-ios-$VERSION.ipa" > SHA256.txt)
echo "IPA: $ROOT/out/VeneraX-ios-$VERSION.ipa"
