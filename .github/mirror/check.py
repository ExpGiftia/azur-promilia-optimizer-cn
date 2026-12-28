"""Read-only checks for MirrorChyan Windows uploads and archived upload runs."""
import json
import os
import re
import subprocess
import sys
import time
from urllib.request import urlopen

from verify import Path, SUMS, manifest, require, sha, verify

LANG = {'cn': 'zh-CN', 'en': 'en'}
REPO = os.environ['GITHUB_REPOSITORY']


def output(key, value):
    with open(os.environ['GITHUB_OUTPUT'], 'a') as f:
        print(f'{key}={value}', file=f)


def summary(line):
    print(line, flush=True)
    with open(os.environ['GITHUB_STEP_SUMMARY'], 'a') as f:
        print(line + '\n', file=f)


def api(endpoint):
    return json.loads(subprocess.check_output(['gh', 'api', f'repos/{REPO}/{endpoint}']))


def get_tag(tag):
    require(re.fullmatch(r'v[0-9]+\.[0-9]+\.[0-9]+', tag), 'Expected a stable vX.Y.Z tag')
    return tag


def archive(run, tag):
    require(run.isdecimal(), 'Invalid run ID')
    route = 'actions/runs/' + run
    info = api(route)
    require(info['path'] == '.github/workflows/mirrorchyan_release.yml'
            and info['conclusion'] == 'success' and info['head_repository']['full_name'] == REPO,
            'Expected a successful upload in this repository')
    jobs = api(route + '/jobs')['jobs']
    for rid in LANG:
        resource = 'azur-promilia-optimizer-' + rid
        require(any(step['conclusion'] == 'success' and
                    (step['name'] == 'Upload ' + resource or
                     (resource + ', win,' in job['name'] and
                      step['name'].startswith('Run MirrorChyan/uploading-action@')))
                    for job in jobs for step in job['steps']), 'Upload not proven for ' + rid)
        subprocess.run(['gh', 'run', 'download', run, '-R', REPO, '-D', 'packages',
                        '-n', f'MirrorChyan-{resource}-{tag}-win-x64-stable'], check=True)
    summary(f'只读复查 [上传记录 {run}](https://github.com/{REPO}/actions/runs/{run})')


def prepare():
    run = os.getenv('AUDIT_RUN', '')
    tag = os.getenv('TAG', '')
    if run:
        archive(run, get_tag(tag))
        hashes = None
    else:
        require(not tag or re.fullmatch(r'[a-zA-Z0-9][a-zA-Z0-9._-]*', tag), 'Invalid tag')
        release = api('releases/tags/' + tag if tag else 'releases/latest')
        tag = release['tag_name']
        require(not release['draft'] and not release['prerelease'] and
                re.fullmatch(r'[a-zA-Z0-9][a-zA-Z0-9._-]*', tag), 'Expected stable release')
        assets = {a['name']: a['digest'] for a in release['assets']}
        mac = any(n.startswith('mac') and n.endswith('.zip') for n in assets)
        output('mac', str(mac).lower())
        output('tag', tag)
        if mac and not any(n.startswith('AzurPromilia-CN-Optimizer-GUI-') for n in assets):
            summary('仅 macOS 附件，未检查 Windows。')
            return
        get_tag(tag)
        names = [f'AzurPromilia-CN-Optimizer-GUI-{tag}-{lang}.zip' for lang in LANG.values()]
        require(set(names + [SUMS]) <= assets.keys(), 'Missing Windows ZIP or checksum list')
        subprocess.run(['gh', 'release', 'download', tag, '-R', REPO, '-D', 'packages',
                        '-p', names[0], '-p', names[1], '-p', SUMS], check=True)
        for name in names + [SUMS]:
            require(assets[name] == 'sha256:' + sha(Path('packages', name).read_bytes()),
                    'GitHub asset changed: ' + name)
        hashes = manifest(Path('packages', SUMS).read_bytes())
    summary(f'### Mirror酱 Windows {tag} 弹窗版')
    digests = {}
    for rid, lang in LANG.items():
        name = f'AzurPromilia-CN-Optimizer-GUI-{tag}-{lang}.zip'
        path = Path('packages', name)
        digest = sha(path.read_bytes())
        if hashes is not None:
            require(hashes.get(name) == digest, 'Release checksum mismatch')
        require(digest not in digests.values(), 'Identical language packages')
        verify(path, tag, True)
        digests[name] = digest
        output(rid, str(path))
        summary(f'✅ {lang} 签名、包内清单、版本、启动限制标记和内存盘弹窗版任务注册静态检查通过。'
                f'未实测 Windows 弹窗。ZIP SHA-256 `{digest}`')
    Path('verified.json').write_text(json.dumps(digests))
    output('tag', tag)
    output('windows', 'true')


def channels():
    for name, digest in json.loads(Path('verified.json').read_text()).items():
        require(sha(Path('packages', name).read_bytes()) == digest, 'Local package changed')
    tag = get_tag(os.environ['TAG'])
    pending = {(rid, ch) for rid in LANG for ch in ('stable', 'beta')}
    deadline = time.monotonic() + 180
    while pending:
        for rid, ch in sorted(pending):
            url = f'https://mirrorchyan.com/api/resources/azur-promilia-optimizer-{rid}/latest?os=win&arch=x64&channel={ch}'
            try:
                with urlopen(url, timeout=10) as response:
                    result = json.load(response)
                data = result['data']
                if result['code'] == 0 and data['version_name'] == tag and data['channel'] == ch:
                    pending.remove((rid, ch))
                    summary(f'✅ {LANG[rid]} / {ch} 已报告 {tag}')
            except (OSError, ValueError, TypeError, KeyError) as error:
                print(rid, ch, type(error).__name__, flush=True)
        if pending:
            require(time.monotonic() < deadline, f'Channel verification failed: {sorted(pending)}')
            time.sleep(15)
    summary('中英文上传记录及两个通道检查通过。公开接口仅核对版本，未从 CDN 回下载。未修改 GitHub 附件。')


if __name__ == '__main__':
    {'prepare': prepare, 'channels': channels}[sys.argv[1]]()
