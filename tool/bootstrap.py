#!/usr/bin/env python3
"""Generate official Flutter runners without overwriting VYBELLA source."""
from pathlib import Path
import shutil, subprocess, tempfile, json
root=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='.vybella-runners-',dir=root) as tmp:
 p=Path(tmp)/'vybella'
 subprocess.run(['flutter','create','--project-name','vybella','--org','social.vybella','--platforms','android,ios,windows,macos,web',str(p)],check=True)
 for name in ['android','ios','windows','macos','web']:
  if (root/name).exists():print(f'Skipping existing {name} runner')
  else:shutil.copytree(p/name,root/name)
 for name in ['.metadata']:
  if not (root/name).exists():shutil.copy2(p/name,root/name)
# Copy platform artwork and notification vector into the generated runners.
brand=root/'assets/brand'
for folder,size in [('mdpi',48),('hdpi',72),('xhdpi',96),('xxhdpi',144),('xxxhdpi',192)]:
 target=root/f'android/app/src/main/res/mipmap-{folder}/ic_launcher.png';target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(brand/f'icon-{size}.png',target)
target=root/'android/app/src/main/res/drawable/vybella_notification.xml';target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(root/'tool/vybella_notification.xml',target)
manifest=root/'android/app/src/main/AndroidManifest.xml'
s=manifest.read_text();s=s.replace('android:label="vybella"','android:label="VYBELLA"')
if 'android.permission.INTERNET' not in s:s=s.replace('<application','<uses-permission android:name="android.permission.INTERNET"/><application',1)
if 'android.permission.POST_NOTIFICATIONS' not in s:s=s.replace('<application','<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/><application',1)
manifest.write_text(s)
for plat in ['ios','macos']:
 asset=root/(f'{plat}/Runner/Assets.xcassets/AppIcon.appiconset')
 contents=asset/'Contents.json'
 if not contents.exists():continue
 data=json.loads(contents.read_text())
 for icon in data['images']:
  if not icon.get('size'):continue
  side=round(float(icon['size'].split('x')[0])*float(icon.get('scale','1x').rstrip('x')))
  file=brand/f'icon-{side}.png'
  if not file.exists():continue
  name=icon.get('filename') or f'Vybella-{side}-{icon.get("idiom","universal")}.png'
  # Apple icons must be opaque. The included rounded-square artwork has transparent
  # corners, so use the dedicated opaque export for Apple runners.
  opaque=brand/f'apple-icon-{side}.png'
  shutil.copy2(opaque if opaque.exists() else file,asset/name);icon['filename']=name
 contents.write_text(json.dumps(data,indent=2))
win=root/'windows/runner/resources/app_icon.ico'
if win.parent.exists():shutil.copy2(brand/'favicon.ico',win)
web=root/'web'
for size in [192,512]:
 for name in [f'Icon-{size}.png',f'Icon-maskable-{size}.png']:
  shutil.copy2(brand/f'icon-{size}.png',web/'icons'/name)
shutil.copy2(brand/'favicon.ico',web/'favicon.ico');shutil.copy2(brand/'icon-32.png',web/'favicon.png')
mp=web/'manifest.json';data=json.loads(mp.read_text());data.update(name='VYBELLA',short_name='VYBELLA',description='Your world. Your people.',background_color='#100F19',theme_color='#7353E6');mp.write_text(json.dumps(data,indent=2))
index=web/'index.html';s=index.read_text().replace('<title>vybella</title>','<title>VYBELLA — Your world. Your people.</title>');index.write_text(s)
# Android auth redirect matching the configured allowlisted URI.
s=manifest.read_text()
intent='''<intent-filter><action android:name="android.intent.action.VIEW"/><category android:name="android.intent.category.DEFAULT"/><category android:name="android.intent.category.BROWSABLE"/><data android:scheme="social.vybella.vybella" android:host="auth-callback"/></intent-filter>'''
if 'android:scheme="social.vybella.vybella"' not in s:s=s.replace('</activity>',intent+'</activity>',1)
manifest.write_text(s)
subprocess.run(['flutter','pub','get'],cwd=root,check=True)
print('Runners and brand artwork are installed. Follow docs/SETUP.md for Supabase and native capabilities.')
