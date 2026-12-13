#!/usr/bin/env python3
"""Install public Google iOS client identifiers and app auth callback URL schemes."""
from pathlib import Path
import json, plistlib, sys
root = Path(__file__).resolve().parents[1]
config_path = Path(sys.argv[1]) if len(sys.argv) > 1 else root / 'supabase-config.json'
config = json.loads(config_path.read_text())
ios_id = config.get('GOOGLE_IOS_CLIENT_ID', '')
web_id = config.get('GOOGLE_WEB_CLIENT_ID', '')
if ios_id and (not ios_id.endswith('.apps.googleusercontent.com') or not web_id.endswith('.apps.googleusercontent.com')):
    raise SystemExit('Supply valid public iOS and Web OAuth client IDs first. No secrets belong in this file.')
for platform in ['ios', 'macos']:
    path = root / platform / 'Runner' / 'Info.plist'
    data = plistlib.loads(path.read_bytes())
    groups = data.setdefault('CFBundleURLTypes', [])
    schemes = {'social.vybella.vybella'}
    if platform == 'ios' and ios_id:
        data['GIDClientID'] = ios_id
        data['GIDServerClientID'] = web_id
        schemes.add('.'.join(reversed(ios_id.split('.'))))
    existing = {s for group in groups for s in group.get('CFBundleURLSchemes', [])}
    for scheme in sorted(schemes - existing):
        groups.append({'CFBundleURLSchemes': [scheme]})
    path.write_bytes(plistlib.dumps(data, fmt=plistlib.FMT_XML, sort_keys=False))
print('Installed public Apple callback configuration. Signing, keychain entitlements and device testing still required.')
