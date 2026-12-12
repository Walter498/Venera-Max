"""Select an installed Xcode with an iOS >=26 SDK; never silently build glass UI with SDK18."""
from pathlib import Path
import re,subprocess
apps=[]
for app in Path('/Applications').glob('Xcode*.app'):
    found=re.match(r'Xcode_(\d+)(?:\.(\d+))?',app.stem)
    if found and int(found[1])>=26:
        apps.append(((int(found[1]),int(found[2] or 0)),app))
assert apps,'No installed Xcode 26+; native Liquid Glass requires an SDK26+ build'
# Prefer the highest stable installed SDK. Deployment target stays iOS15.1.
version,app=max(apps)
subprocess.run(['sudo','xcode-select','--switch',str(app)],check=True)
subprocess.run(['xcodebuild','-version'],check=True)
sdk=subprocess.check_output(['xcrun','--sdk','iphoneos','--show-sdk-version'],text=True).strip()
assert int(sdk.split('.')[0])>=26,sdk
print('Native glass build SDK:',sdk)
