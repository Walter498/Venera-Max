#!/usr/bin/env bash
set -euo pipefail
mkdir -p build/glass-regression
python3 tool/select_native_glass_xcode.py
flutter config --enable-swift-package-manager
flutter pub get
python3 tool/fix_onnx_spm.py
ruby tool/configure_glass_regression.rb
runtime=$(xcrun simctl list runtimes -j | python3 -c 'import json,sys;d=json.load(sys.stdin);r=[x for x in d["runtimes"] if x.get("isAvailable") and x["name"].startswith("iOS ") and int(x["version"].split(".")[0])>=26];print(sorted(r,key=lambda x:tuple(map(int,x["version"].split("."))))[-1]["identifier"])')
device=$(xcrun simctl create Venera-3012-Regression com.apple.CoreSimulator.SimDeviceType.iPhone-16-Pro "$runtime")
printf '%s\n' "$device" > build/glass-regression/device.txt
xcrun simctl boot "$device"
xcrun simctl bootstatus "$device" -b
flutter build ios --simulator --debug --no-codesign -t tool/glass_regression.dart 2>&1 | tee build/glass-regression/build.log
app=build/ios/iphonesimulator/Runner.app
xcrun simctl install "$device" "$app"
container=$(xcrun simctl get_app_container "$device" io.github.kyosee.venera data)
mkdir -p "$container/Library/Application Support"
curl -fL --retry 2 'https://raw.githubusercontent.com/google/fonts/main/ofl/lato/Lato-Regular.ttf' -o "$container/Library/Application Support/fixture.ttf"
set +e
xcodebuild -workspace ios/Runner.xcworkspace -scheme GlassRegression -configuration Debug -destination "platform=iOS Simulator,id=$device" -resultBundlePath build/glass-regression/UI.xcresult -only-testing:GlassRegressionUITests CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY='' test 2>&1 | tee build/glass-regression/test.log
result=${PIPESTATUS[0]}
set -e
xcrun simctl io "$device" screenshot build/glass-regression/final.png || true
xcrun xcresulttool export attachments --path build/glass-regression/UI.xcresult --output-path build/glass-regression/screenshots || true
if [ -f "$container/Library/Application Support/regression-errors.txt" ]; then
  cp "$container/Library/Application Support/regression-errors.txt" build/glass-regression/flutter-errors.txt
  result=1
fi
printf '%s\n' "$result" > build/glass-regression/exit.txt
exit "$result"
