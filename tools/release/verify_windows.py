"""Verify distribution files, isolated startup and SteamPipe mappings. No network calls."""
from pathlib import Path
import concurrent.futures, hashlib, json, os, re, shutil, subprocess, sys, zipfile
from build_windows import ROOT, QA, EXE, checksum, require

tag=sys.argv[1]
require(re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+-[a-zA-Z0-9_-]+',tag),'Invalid tag')
dist=ROOT/'delivery'/tag
result=QA/tag/'verification'
result.mkdir(parents=True,exist_ok=True)
def verify_files():
    zipname=dist/('AnimalExpedition-'+tag+'-win64.zip')
    require((dist/'ZIP-SHA256.txt').read_text().split()[0]==checksum(zipname),'Archive hash differs')
    manifest={row[66:]:row[:64] for row in (dist/'SHA256SUMS.txt').read_text().splitlines()}
    with zipfile.ZipFile(zipname) as z:
        require(len(z.namelist())==len(manifest) and set(z.namelist())==set(manifest),'Unexpected ZIP content')
        for name,h in manifest.items():
            require(name in [EXE,'AnimalExpedition.pck'] or (name.startswith('Licenses/') and '..' not in name.split('/')),'Unexpected depot path')
            require(checksum(dist/'windows'/name)==h,'Hash mismatch '+name)
        z.extractall(result/'windows')
    for name,h in manifest.items():require(checksum(result/'windows'/name)==h,'Extracted file changed '+name)
    print('Archive matches depot',len(manifest),zipname.stat().st_size,'bytes',flush=True)
    export=(QA/tag/'export.stdout').read_text(encoding='utf8')
    paths=set(re.findall(r'res://([^\s\x1b]+)',export))
    for prefix in ['artifacts/','tools/','assets/animals_preview/','outputs/','delivery/','scenes/developer_console/','custom_nodes/developer_commands','addons/','steam_appid.txt']:
        require(not any(p.startswith(prefix) for p in paths),'Non-shipping entry '+prefix)
    for src in (ROOT/'data').rglob('*.json'):
        require(src.relative_to(ROOT).as_posix() in paths, 'Missing packaged catalog '+str(src))
    for prefix in ('art/skill_icons/manifest','effects/animal_combat/manifest','effects/pixelfx_adapted/manifest','sfx/animal_recordings_v2/manifest','music/expedition_score'):
        require('assets/'+prefix+'.json' in paths,'Missing content '+prefix)
    print('Checked export manifest, game data and language catalogs',len(paths),flush=True)

def verify_vdf():
    steam=result/'steam'
    steam.mkdir(exist_ok=True)
    shutil.copy2(dist/'steam/Prepare-Steam.ps1',steam)
    shutil.copy2(dist/'SHA256SUMS.txt',result)
    for action in ('preview','upload'):
        args=['pwsh' if shutil.which('pwsh') else 'powershell.exe','-NoProfile','-File',str(steam/'Prepare-Steam.ps1'),'-AppId','123456789','-DepotId','123456790']
        if action=='upload':args.append('-MakeUploadFile')
        subprocess.run(args,check=True,timeout=90)
        s=(steam/f'app_{action}.vdf').read_text(encoding='utf8')
        require('"ContentRoot" "..\\windows"' in s and 'SetLive' not in s and ('"Preview" "'+('1' if action=='preview' else '0')+'"') in s,'Invalid depot mapping')
    print('Both VDF templates validated locally. No upload.',flush=True)

def boot(code):
    dest=result/('startup_'+code)
    env=os.environ.copy()
    env['APPDATA']=env['LOCALAPPDATA']=str(dest/'sandbox')
    profile=Path(env['APPDATA'])/'AnimalExpeditionPixel'
    profile.mkdir(parents=True,exist_ok=True)
    cfg=profile/'settings.cfg'
    if code!='fresh':
        cfg.write_text('[settings]\nlanguage="'+code+'"\nmaster_volume=0\n',encoding='utf8')
        old=checksum(cfg)
    with (dest/'boot.stdout').open('wb') as f:
        p=subprocess.run([str(result/'windows'/EXE),'--audio-driver','Dummy','--headless','--quit-after','120','--verbose',
                          '--log-file',str(dest/'startup.log'),'--fixed-fps','60'],cwd=result/'windows',env=env,
                          timeout=150,stdout=f,stderr=f)
    messages=(dest/'boot.stdout').read_text(encoding='utf8',errors='replace')
    alerts=[line for line in messages.splitlines() if re.search(r'(ERROR:|SCRIPT ERROR|WARNING:|Leaked instance:)',line)]
    if code!='fresh':require(cfg.exists() and checksum(cfg)==old,'Changed preference file '+code)
    require(p.returncode==0 and 'scenes/main/main.tscn' in messages and 'developer_console.gd' not in messages and not alerts,code+' boot '+str(p.returncode)+' '+str(alerts[:4]))
    if code not in ['fresh','zh_CN','en']:require('localization/'+code+'.json' in messages,code+' locale not loaded')
    print(code,'main loaded, no warnings or errors',flush=True)
verify_files()
verify_vdf()
with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
    list(pool.map(boot,['fresh','zh_CN','en','de','es','pt_BR','zh_TW','ru']))
print('WINDOWS VERIFIED')
