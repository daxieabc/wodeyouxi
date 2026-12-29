"""Build an isolated Godot 4.7.2 x64 release from the project. No Steam account needed."""
from pathlib import Path
import argparse, hashlib, os, re, shutil, subprocess, sys, zipfile

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
QA = ROOT / 'artifacts/release_1215'
TEMPLATE_SHA256 = 'd34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562'
EXE = 'AnimalExpedition.exe'
CATEGORIES = ('assets', 'custom_nodes', 'data', 'scenes', 'components')
EXTENSIONS = set('.png .svg .wav .ogg .otf .ttf .json .tres .res .gd .tscn .scn .gdshader .gdshaderinc .import .uid .webp .jpg'.split())
def checksum(path):
    with path.open('rb') as file:
        return hashlib.file_digest(file,'sha256').hexdigest()

def require(ok, reason):
    if not ok:
        raise SystemExit(reason)

def inputs():
    for catalog in CATEGORIES:
        for top, dirs, files in os.walk(ROOT/catalog):
            dirs[:] = [d for d in dirs if d not in ('animals_preview','developer_console') and not d.startswith('.')]
            for filename in files:
                if filename in ('developer_commands.gd','developer_commands.gd.uid'): continue
                src = Path(top)/filename
                if src.suffix.lower() in EXTENSIONS:
                    yield src.relative_to(ROOT)

def prepare(stage,template,version):
    stage.mkdir(parents=True,exist_ok=True)
    relative_files=set(inputs()) | {Path('default_bus_layout.tres')}
    # A staging folder may be reused only when it contains no obsolete input.
    for sub in CATEGORIES:
        for item in (stage/sub).rglob('*'):
            if item.is_file() and item.suffix not in ('.uid','.import') and item.relative_to(stage) not in relative_files:
                raise SystemExit('Obsolete staged file. Use a new --build tag: '+str(item))
    for rel in sorted(relative_files):
        src, dest = ROOT/rel, stage/rel
        if dest.exists() and src.stat().st_size==dest.stat().st_size and src.stat().st_mtime_ns==dest.stat().st_mtime_ns:
            continue
        if dest.exists() and src.suffix=='.import' and src.read_bytes()==dest.read_bytes():
            continue
        dest.parent.mkdir(parents=True,exist_ok=True)
        shutil.copy2(src,dest)
    cfg=(ROOT/'project.godot').read_text(encoding='utf8')
    cfg=re.sub(r'(?m)^DeveloperConsole=.*\n','',cfg)
    require('DeveloperConsole' not in cfg and 'res://scenes/main/main.tscn' in cfg, 'Check autoload/main scene')
    (stage/'project.godot').write_text(cfg,encoding='utf8')
    preset=(HERE/'windows.cfg').read_text(encoding='utf8').replace('@TEMPLATE@',template.as_posix()).replace('@VERSION@',version)
    (stage/'export_presets.cfg').write_text(preset,encoding='utf8')
    print(len(relative_files),'runtime inputs in',stage,flush=True)

def notices(dest):
    dest.mkdir(parents=True,exist_ok=True)
    shutil.copyfile(ROOT/'LICENSE',dest/'OriginalProject-MIT.txt')
    for rel in ('assets/sfx/CREDITS.md','assets/sfx/animal_recordings_v2/CREDITS.txt',
                'assets/effects/pixelfx_adapted/LICENSE','assets/effects/pixelfx_adapted/NOTICE.md'):
        target=dest/rel.removeprefix('assets/')
        target.parent.mkdir(parents=True,exist_ok=True)
        shutil.copyfile(ROOT/rel,target)
    font=ROOT/'assets/font'
    for src in font.rglob('*.txt'):
        target=dest/'font'/src.relative_to(font)
        target.parent.mkdir(parents=True,exist_ok=True)
        shutil.copyfile(src,target)

def godot(editor,src,folder,name,*arguments):
    env=os.environ.copy()
    user=folder/'sandbox'
    user.mkdir(parents=True,exist_ok=True)
    env['APPDATA']=env['LOCALAPPDATA']=str(user)
    logfile=folder/(name+'.log')
    with (folder/(name+'.stdout')).open('wb') as out:
        project=[] if name=='smoke' else ['--path',str(src)]
        p=subprocess.run([str(editor),'--headless','--audio-driver','Dummy',*project,'--log-file',str(logfile),*map(str,arguments)],
                        env=env, cwd=src,stdout=out,stderr=out,timeout=900)
    messages=(folder/(name+'.stdout')).read_text(encoding='utf8',errors='replace')
    if logfile.is_file(): messages+='\n'+logfile.read_text(encoding='utf8',errors='replace')
    problems=[line for line in messages.splitlines() if re.search(r'(SCRIPT ERROR|ERROR:|WARNING:)',line)]
    print(name,p.returncode,'alerts',len(problems),*problems[:5],sep=' ',flush=True)
    require(p.returncode==0 and not problems,'Inspect '+str(logfile))
    
def archive(folder,windows):
    files=sorted(p for p in windows.rglob('*') if p.is_file())
    allowed={EXE, 'AnimalExpedition.pck','Licenses'}
    require({p.name for p in windows.iterdir()}==allowed, 'Inspect unexpected build output')
    require(all(f.suffix.lower() in ['.txt','.md','.exe','.pck',''] for f in files), 'Check depot')
    manifest=folder/'SHA256SUMS.txt'
    manifest.write_text(''.join(checksum(path)+'  '+path.relative_to(windows).as_posix()+'\n' for path in files),encoding='ascii')
    zpath=folder/('AnimalExpedition-'+folder.name+'-win64.zip')
    with zipfile.ZipFile(zpath,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=4) as z:
        for p in files:z.write(p,p.relative_to(windows).as_posix())
    with zipfile.ZipFile(zpath) as z:
        require(z.testzip() is None and len(z.namelist())==len(files), 'Archive check failed')
    (folder/'ZIP-SHA256.txt').write_text(checksum(zpath)+'  '+zpath.name+'\n',encoding='ascii')
    print('ZIP verified',zpath,zpath.stat().st_size,flush=True)

def default_editor():
    local = Path(ROOT.anchor) / 'Godot_v4.7.2-stable_win64_console.exe'
    return Path(os.getenv('GODOT_BIN') or shutil.which('godot4') or shutil.which('godot') or local)

def default_template():
    home = Path(os.getenv('APPDATA') or Path.home() / '.local/share')
    return home / 'Godot/export_templates/4.7.2.stable/windows_release_x86_64.exe'

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--editor',type=Path,default=default_editor())
    parser.add_argument('--template',type=Path,default=default_template())
    parser.add_argument('--build',default='rc1')
    parser.add_argument('--reuse-stage',help='Existing private staging cache tag, for example 0.9.0-rc1')
    args=parser.parse_args()
    require(re.fullmatch(r'[a-zA-Z0-9_-]+',args.build),'Invalid build name')
    version=re.search(r'config/version="([0-9]+\.[0-9]+\.[0-9]+)"',(ROOT/'project.godot').read_text(encoding='utf8'))[1]
    tag=version+'-'+args.build
    require(args.editor.is_file(),'Godot editor missing')
    require(args.template.is_file() and checksum(args.template)==TEMPLATE_SHA256,'Use official 4.7.2 Windows x64 release template')
    folder=QA/tag
    stage=folder/'source'
    if args.reuse_stage:
        require(re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+-[a-zA-Z0-9_-]+',args.reuse_stage),'Invalid cache tag')
        stage=QA/args.reuse_stage/'source'
        require((stage/'export_presets.cfg').is_file(), 'Missing build cache')
    deliver=ROOT/'delivery'
    deliver.mkdir(exist_ok=True)
    (deliver/'.gdignore').touch()
    dist=deliver/tag
    windows=dist/'windows'
    require(not (dist/'ZIP-SHA256.txt').exists(),'Build already archived. Use a different --build tag.')
    windows.mkdir(parents=True,exist_ok=True)
    (dist/'steam').mkdir(exist_ok=True)
    shutil.copyfile(HERE/'Prepare-Steam.ps1',dist/'steam/Prepare-Steam.ps1')
    prepare(stage,args.template.absolute(),version)
    # The theme preloads a font before Godot's first import pass. On a clean
    # machine, populate the cache without starting project autoloads first.
    if not list((stage/'.godot/imported').glob('unifont*.fontdata')):
        config=stage/'project.godot'
        saved=config.read_bytes()
        try:
            config.write_text('config_version=5\n[application]\nconfig/name="ImportAssets"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n',encoding='utf8')
            godot(args.editor.absolute(),stage,folder,'bootstrap','--editor','--import','--quit')
        finally:
            config.write_bytes(saved)
    godot(args.editor.absolute(),stage,folder,'import','--editor','--import','--quit')
    notices(windows/'Licenses')
    # Generate the engine's license index without loading the game's audio system.
    license_dir=folder/'notices'
    license_dir.mkdir(exist_ok=True)
    (license_dir/'project.godot').write_text('config_version=5\n',encoding='ascii')
    shutil.copyfile(HERE/'engine_notices.gd',license_dir/'engine_notices.gd')
    godot(args.editor.absolute(),license_dir,folder,'licenses','--script','res://engine_notices.gd','--',windows/'Licenses/Godot.txt')
    godot(args.editor.absolute(),stage,folder,'export','--export-release','Windows Steam',windows/EXE)
    require((windows/EXE).stat().st_size>10000000 and (windows/'AnimalExpedition.pck').stat().st_size>100000000,'Output looks incomplete')
    require((windows/'Licenses/Godot.txt').stat().st_size>30000,'Missing Godot license notices')
    # Run in real time so the audio thread also gets its mix cycles.
    godot(windows/EXE,windows,folder,'smoke','--quit-after','120','--max-fps','60','--verbose')
    archive(dist,windows)
