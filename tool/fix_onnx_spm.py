"""Keep ORT 1.23.0's complete Objective-C bindings; prune only unused extensions.

The native Flutter plugin imports onnxruntime_objc and ort_value.h from the
upstream OnnxRuntimeBindings target. A binary-only shim is NOT equivalent.
Identity, binding source, internal headers, exclusions and SPM_BUILD are kept.
All fetches verify TLS and the binary archive uses its upstream SHA256.
"""
from __future__ import annotations
import hashlib
import json
import os
import re
import subprocess
from pathlib import Path

URL = 'https://github.com/masicai/onnxruntime-swift-package-manager'
COMMIT = '57f28b1fdd6fe33585370b146a46c597d6750953'
CHECKSUM = '4bd86356e2d5aab1b8ece609bb9caa63161a6d79d21244da007f9fda6830ff3b'
ZIP = URL + '/releases/download/1.23.1/onnxruntime-libs-1.23.0.zip'
IDENTITY = 'onnxruntime-swift-package-manager'


def matching_end(text: str, start: int, opening: str, closing: str) -> int:
    depth, string, escape, line_comment = 0, False, False, False
    for i in range(start, len(text)):
        char = text[i]
        if line_comment:
            if char == '\n': line_comment = False
            continue
        if string:
            if escape: escape = False
            elif char == '\\': escape = True
            elif char == '"': string = False
            continue
        if char == '"': string = True; continue
        if text[i:i+2] == '//': line_comment = True; continue
        if char == opening: depth += 1
        elif char == closing:
            depth -= 1
            if depth == 0: return i + 1
    raise ValueError('Unbalanced Swift declaration')


def prune_extensions(text: str) -> str:
    marker = 'if let ext_pod_archive_path'
    assert text.count(marker) == 1
    start = text.index(marker)
    first_open = text.index('{', start)
    first_end = matching_end(text, first_open, '{', '}')
    tail = first_end
    if text[tail:].lstrip().startswith('else'):
        second_open = text.index('{', tail)
        tail = matching_end(text, second_open, '{', '}')
    text = text[:start] + text[tail:]
    for kind, name in [('library', 'onnxruntime_extensions'),
                       ('target', 'OnnxRuntimeExtensions'),
                       ('testTarget', 'OnnxRuntimeExtensionsTests')]:
        pattern = r'\.' + kind + r'\(name:\s*"' + re.escape(name) + '"'
        matches = list(re.finditer(pattern, text))
        assert len(matches) == 1, (kind, name, len(matches))
        start = matches[0].start()
        end = matching_end(text, text.index('(', start), '(', ')')
        after = end
        while after < len(text) and text[after] in ' \t': after += 1
        if after < len(text) and text[after] == ',': end = after + 1
        text = text[:start] + text[end:]
    for required in ['OnnxRuntimeBindings', 'path: "objectivec"', '.define("SPM_BUILD")', CHECKSUM]:
        assert required in text, required
    assert 'download.onnxruntime.ai' not in text
    assert not re.search(r'\.target\(name:\s*"OnnxRuntimeExtensions"', text)
    return text


def main() -> None:
    cache = Path(os.environ.get('PUB_CACHE', str(Path.home()/'.pub-cache')))/'git'
    plugins = [p for p in cache.glob('flutter_onnxruntime-*/ios/flutter_onnxruntime/Package.swift')]
    assert len(plugins) == 1, f'Expected one pinned plugin manifest, got {len(plugins)}'
    plugin = plugins[0]
    local = Path.cwd()/'build'/'native-dependencies'/IDENTITY
    local.parent.mkdir(parents=True, exist_ok=True)
    if not (local/'.git').exists():
        subprocess.run(['git', 'clone', '--depth', '1', '--branch', '1.23.1', URL, str(local)], check=True)
    resolved = subprocess.check_output(['git', '-C', str(local), 'rev-parse', 'HEAD'], text=True).strip()
    assert resolved == COMMIT, f'ORT tag unexpectedly moved: {resolved}'
    original = subprocess.check_output(['git', '-C', str(local), 'show', f'{COMMIT}:Package.swift'], text=True)
    manifest = local/'Package.swift'
    manifest.write_text(prune_extensions(original))
    assert (local/'objectivec/include/ort_value.h').is_file()
    assert (local/'objectivec/include/onnxruntime.h').is_file()
    # SwiftPM generates OnnxRuntimeBindings' modulemap from objectivec/include;
    # the source repository intentionally has no checked-in module.modulemap.
    binary = local.parent/'onnxruntime-libs-1.23.0.zip'
    if not binary.exists():
        subprocess.run(['curl', '--fail', '--location', '--retry', '3', '--output', str(binary), ZIP], check=True)
    actual = hashlib.sha256(binary.read_bytes()).hexdigest()
    assert actual == CHECKSUM, f'ORT binary checksum mismatch: {actual}'
    # Keep the upstream binary URL/checksum in the package. Xcode verifies it
    # again. The explicit check above detects CDN/artifact trouble before build.
    text = plugin.read_text()
    pattern = r'\.package\(url:\s*"' + re.escape(URL) + r'",\s*exact:\s*"[0-9.]+"\)'
    text, count = re.subn(pattern, '.package(path: '+json.dumps(str(local))+')', text)
    assert count == 1, 'Pinned Flutter plugin dependency did not match exactly'
    plugin.write_text(text)
    subprocess.run(['swift', 'package', '--package-path', str(local), 'dump-package'], check=True,
                   stdout=(local.parent/'onnx-package.json').open('w'))
    print('Validated full ONNX bindings, unchanged 1.23.0 binary and pruned extension graph.')
    print('Plugin:', plugin)
    print('Commit:', resolved)

if __name__ == '__main__':
    main()
