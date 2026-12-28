"""Verify signed Windows packages without launching any downloaded program."""
import hashlib
import os
import re
import subprocess
import tempfile
import zipfile
from pathlib import Path

CERT = '281e42ad58bac17dad58ddd3b3b2cd06dcff8ac18c953733686cc77a1021ce82'
SUMS = 'SHA256SUMS.txt'


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def package_path(name):
    name = name.replace('\\', '/')
    for part in name.split('/'):
        require(part and part[-1] not in ' .' and
                not re.search(r'[\x00-\x1f:*?"<>|]', part) and
                not re.match(r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)', part, re.I),
                'Unsafe package path')
    require(not name.lower().startswith('.azur-'), 'Reserved update path')
    return name


def manifest(data):
    result, seen = {}, set()
    for line in data.decode('utf-8-sig').splitlines():
        match = re.fullmatch(r'([a-fA-F0-9]{64})  (.+)', line)
        require(match, 'Invalid SHA256SUMS entry')
        name = package_path(match[2])
        require(name.casefold() not in seen, 'Duplicate checksum')
        seen.add(name.casefold())
        result[name] = match[1].lower()
    return result


def resource(pe, number):
    """Read the single RT_RCDATA/212 resource used by gui/native/ram.c."""
    node = pe.resources
    for resource_id in (10, number):
        require(node is not None and node.is_directory, 'Missing RamCache resource directory')
        matches = [child for child in node.childs if not child.has_name and child.id == resource_id]
        require(len(matches) == 1, 'Missing or ambiguous RamCache resource')
        node = matches[0]
    languages = list(node.childs) if node.is_directory else []
    require(len(languages) == 1 and languages[0].is_data and not languages[0].has_name,
            'Expected a single RamCache.ps1 language resource')
    return bytes(languages[0].content)


def ram_script(pe):
    return resource(pe, 212).decode('utf-8-sig')


# Reviewed task registration block from the signed MirrorChyan build. Keep it
# independent of the checkout, which may contain a different release variant.
RAM_POPUP_TASKS = """
        PrepareLinks $state
        $principal = New-ScheduledTaskPrincipal -UserId $sid -LogonType Interactive -RunLevel Highest
        $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew
        $exe = Join-Path $PSHOME 'powershell.exe'
        $mountAction = New-ScheduledTaskAction -Execute $exe -Argument ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" -Action Rebuild' -f $installedScript)
        Register-ScheduledTask -TaskName $mountTask -Action $mountAction -Trigger (New-ScheduledTaskTrigger -AtLogOn -User $sid) -Principal $principal -Settings $settings | Out-Null
        if ($Manual) { Disable-ScheduledTask -TaskName $mountTask | Out-Null }
        $cleanAction = New-ScheduledTaskAction -Execute $exe -Argument ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" -Action Clean' -f $installedScript)
        $trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 5) -RepetitionDuration (New-TimeSpan -Days 3650)
        Register-ScheduledTask -TaskName $cleanTask -Action $cleanAction -Trigger $trigger -Principal $principal -Settings $settings | Out-Null
"""


def verify_ram_popup(script):
    """Check the signed script's known Setup layout, not runtime window visibility."""
    # Normal builds retain the old command line for migration. Require the actual
    # action/registration pairs in order, with no alternative task host or rewrites.
    script = script.replace('\r\n', '\n')
    setups = re.findall(r"^    if \(\$Action -eq 'Setup'\) \{(\n.*?)^    \}$", script, re.M | re.S)
    # Only accept the current single-line PowerShell syntax. A block comment
    # or here-string could contain an inactive copy of the registration block.
    require(len(setups) == 1 and not re.search(r'''<#|@['"][ \t]*$|\x00''', script, re.M),
            'Cannot identify RamCache Setup block')
    require(not re.search(r'\$taskHost\b|\bSet-ScheduledTask\b', script, re.I) and
            len(re.findall(r'\bNew-ScheduledTaskAction\b', script, re.I)) == 2 and
            len(re.findall(r'\bRegister-ScheduledTask\b', script, re.I)) == 2,
            'Unexpected RamCache task host or task count')

    require(RAM_POPUP_TASKS in setups[0],
            'Expected interactive direct PowerShell registration for RamCache Rebuild and Clean')


def verify(path, tag, popup):
    import lief
    with tempfile.TemporaryDirectory() as tmp, zipfile.ZipFile(path) as z:
        files = {n.replace('\\', '/'): n for n in z.namelist()}
        require(len(files) == len(z.infolist()) and
                sum(i.file_size for i in z.infolist()) < 512*1024*1024, 'Unexpected ZIP')
        for name in files:
            require(':' not in name and not {'', '.', '..'}.intersection(name.split('/')), 'Unsafe ZIP path')
        require(len({package_path(n).casefold() for n in files}) == len(files), 'ZIP aliases')
        require(all((i.external_attr >> 16) & 0xf000 != 0xa000 and not i.external_attr & 0x400
                    for i in z.infolist()), 'ZIP link')
        require(all(0 < z.getinfo(files[n]).file_size <= 1048576 for n in (SUMS, SUMS+'.p7s')),
                'Invalid manifest size')
        checks = manifest(z.read(SUMS))
        require(not {SUMS, SUMS+'.p7s'} & set(checks), 'Self-referential manifest')
        require(set(checks) | {SUMS, SUMS+'.p7s'} == set(files), 'Unexpected ZIP contents')
        require({'Optimizer.exe', 'AzurPromilia-CodeSigning.cer'} <= set(checks), 'Incomplete package')
        cert = z.read('AzurPromilia-CodeSigning.cer')
        require(sha(cert) == CERT, 'Unexpected certificate')
        for name in (SUMS, SUMS+'.p7s', 'Optimizer.exe'):
            Path(tmp, name).write_bytes(z.read(name))

        def openssl(*args):
            return subprocess.check_output(['openssl', *args], cwd=tmp)

        openssl('cms', '-verify', '-binary', '-inform', 'DER', '-in', SUMS+'.p7s',
                '-content', SUMS, '-noverify', '-signer', 'signer.pem', '-out', os.devnull)
        require(Path(tmp, 'signer.pem').read_bytes().count(b'BEGIN CERTIFICATE') == 1 and
                openssl('x509', '-in', 'signer.pem', '-outform', 'DER') == cert, 'Wrong CMS signer')
        for name, digest in checks.items():
            require(sha(z.read(files[name])) == digest, 'Package file hash mismatch')
        pe = lief.PE.parse(str(Path(tmp, 'Optimizer.exe')))
        require(pe and len(pe.signatures) == 1 and
                pe.verify_signature() == lief.PE.Signature.VERIFICATION_FLAGS.OK and
                bytes(pe.signatures[0].signers[0].cert.raw) == cert, 'Invalid Authenticode')
        exe = z.read('Optimizer.exe')
        def has(key):
            return (key + '\0').encode('utf-16le') in exe
        require(has(tag[1:]) and has('cPlay'), 'Wrong version or missing launch UI')
        require(all(has(k) == popup for k in ('cnLaunchPaused', 'cnLaunchAdvice', 'cnOptimizeOnly')),
                'Wrong launch variant')
        if tag == 'v2.3.1':
            language = 'cn' if Path(path).name.endswith('-zh-CN.zip') else 'en'
            require(Path(path).name.endswith(('-zh-CN.zip', '-en.zip')), 'Missing package language')
            require(has('CN-' + language + ('-popup' if popup else '-full')), 'Wrong package identity')
            require(resource(pe, 215) == cert and has('--verify-package'), 'Missing startup check')
            if not popup:
                require(sha(resource(pe, 214)) == 'a8fe2ac9ca3d6494e8870b49e242f59c621de0846c89f855b62cead0fcf91ec2'
                        and 'Install-RamTaskHost' in ram_script(pe), 'Missing normal task host')
        if popup:
            verify_ram_popup(ram_script(pe))
