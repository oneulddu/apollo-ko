#!/usr/bin/env python3
"""Read a release source tree and IPA without executing either."""
import argparse
import json
from pathlib import Path
import plistlib
import re
import struct
import zipfile


def sections(binary):
    if binary[:4] != b'\xcf\xfa\xed\xfe':
        raise ValueError("expected thin 64-bit little-endian Apollo executable")
    offset = 32
    for _ in range(struct.unpack_from('<I', binary, 16)[0]):
        command, size = struct.unpack_from('<II', binary, offset)
        if command == 0x19:  # LC_SEGMENT_64
            for i in range(struct.unpack_from('<I', binary, offset + 64)[0]):
                pos = offset + 72 + i * 80
                name, length, start = struct.unpack_from('<16s24xQI', binary, pos)
                if name.rstrip(b'\0') in (b'__cstring', b'__objc_classname'):
                    yield name.rstrip(b'\0'), binary[start:start + length].decode(
                        'utf8', errors='replace').split('\0')
        offset += size


def candidate(text):
    return (text == text.strip() and re.match(r'[A-Z]', text)
            and re.fullmatch(r"""[\w @%+&/.,'’"“”?!:();…–-]+""", text)
            and '_' not in text and (' ' in text or re.fullmatch('[A-Z][a-z]+', text)))


def extract(src, ipa):
    groups = {k: set() for k in ('apollo_binary', 'apollo_settings_index',
                                  'reborn_settings', 'reborn_alerts', 'reborn_menus')}
    files = [p for p in src.rglob('*') if p.suffix in ('.h', '.m', '.xm', '.swift')]
    if not files:
        raise ValueError('no source files found')
    for path in files:
        code = path.read_text()
        if path.name == 'ApolloSettingsSearchNativeIndex.h':
            groups['apollo_settings_index'].update(re.findall(r'@\[@"([^"]+)"', code))
            continue
        literals = r'"((?:[^"\\\n]|\\.)+)"'
        for match in re.finditer(('' if path.suffix == '.swift' else '@') + literals, code):
            prefix = code[code.rfind('\n', 0, match.start()) + 1:match.start()]
            if re.search(r'alertControllerWithTitle|UIAlert|message:|alertTitle', prefix):
                group = 'reborn_alerts'
            elif re.search(r'actionWithTitle|menuWithTitle|UIAction|UIMenu|ActionMenu', prefix + path.stem):
                group = 'reborn_menus'
            elif 'settings' in str(path.relative_to(src)).lower() or 'CustomAPI' in path.name:
                group = 'reborn_settings'
            else:
                continue
            text = match[1].replace(r'\"', '"')
            if candidate(text):
                groups[group].add(text)
    with zipfile.ZipFile(ipa) as z:
        app = 'Payload/Apollo.app/'
        info = plistlib.loads(z.read(app + 'Info.plist'))
        for binary in ('Apollo', 'Frameworks/ApolloReborn.dylib'):
            controllers = groups[binary.split('/')[-1] + '_controllers'] = set()
            for section, strings in sections(z.read(app + binary)):
                controllers.update(s for s in strings if re.fullmatch(
                    r'[\w.]*?(Settings|Alert|Menu|Options|CustomAPI)\w*Controller', s))
                if binary == 'Apollo' and section == b'__cstring':
                    groups['apollo_binary'].update(s for s in strings if candidate(s))
        resources = [n[len(app):] for n in z.namelist() if n.startswith(app) and
                     '/' not in n[len(app):].rstrip('/') and n.endswith(('.lproj/', '.strings'))]
        for name in resources:
            if name.endswith('.strings'):
                groups[name] = set(plistlib.loads(z.read(app + name)))
    return dict(minimum_ios=info['MinimumOSVersion'], resources=sorted(resources),
                **{k: sorted(v) for k, v in groups.items()})


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('src', type=Path)
    parser.add_argument('ipa', type=Path)
    args = parser.parse_args()
    data = extract(args.src, args.ipa)
    dest = Path(__file__).resolve().parents[1] / 'data/extracted_strings.json'
    dest.parent.mkdir(exist_ok=True)
    dest.write_text(json.dumps(data, indent=2, ensure_ascii=False, sort_keys=True) + '\n')
    print({k: len(v) for k, v in data.items() if isinstance(v, list)})
