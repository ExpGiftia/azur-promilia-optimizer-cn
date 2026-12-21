"""Verify signed Windows packages without launching any downloaded program."""
import hashlib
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


def manifest(data):
    result = {}
    for line in data.decode('utf-8-sig').splitlines():
        match = re.fullmatch(r'([a-fA-F0-9]{64})  (.+)', line)
        require(match, 'Invalid SHA256SUMS entry')
        name = match[2].replace('\\', '/')
        require(name not in result, 'Duplicate checksum')
        result[name] = match[1].lower()
    return result


def verify(path, tag, popup):
    import lief
    with tempfile.TemporaryDirectory() as tmp, zipfile.ZipFile(path) as z:
        files = {n.replace('\\', '/'): n for n in z.namelist()}
        require(len(files) == len(z.infolist()) and
                sum(i.file_size for i in z.infolist()) < 512*1024*1024, 'Unexpected ZIP')
        for name in files:
            require(':' not in name and not {'', '.', '..'}.intersection(name.split('/')), 'Unsafe ZIP path')
        checks = manifest(z.read(SUMS))
        require(set(checks) | {SUMS, SUMS+'.p7s'} == set(files), 'Unexpected ZIP contents')
        require({'Optimizer.exe', 'AzurPromilia-CodeSigning.cer'} <= set(checks), 'Incomplete package')
        cert = z.read('AzurPromilia-CodeSigning.cer')
        require(sha(cert) == CERT, 'Unexpected certificate')
        for name in (SUMS, SUMS+'.p7s', 'Optimizer.exe'):
            Path(tmp, name).write_bytes(z.read(name))

        def openssl(*args):
            return subprocess.check_output(['openssl', *args], cwd=tmp)

        openssl('cms', '-verify', '-binary', '-inform', 'DER', '-in', SUMS+'.p7s',
                '-content', SUMS, '-noverify', '-signer', 'signer.pem', '-out', '/dev/null')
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
