#pragma once
#include "signed_manifest.h"
#include <bcrypt.h>
#pragma comment(lib,"bcrypt.lib")

/* The only non-system executable payload is Optimizer.exe itself. Verify it
   before loading UI resources, workers, command-line actions or the updater. */
static HANDLE integrity_file(const wchar_t *path, DWORD limit, DWORD *size) {
    HANDLE f = CreateFileW(path, GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING,
                           FILE_FLAG_OPEN_REPARSE_POINT | FILE_FLAG_SEQUENTIAL_SCAN, NULL);
    if (f == INVALID_HANDLE_VALUE) return f;
    BY_HANDLE_FILE_INFORMATION info;
    if (!GetFileInformationByHandle(f, &info) || GetFileType(f) != FILE_TYPE_DISK ||
        (info.dwFileAttributes & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT)) ||
        info.nFileSizeHigh || !info.nFileSizeLow || info.nFileSizeLow > limit) {
        CloseHandle(f);
        return INVALID_HANDLE_VALUE;
    }
    *size = info.nFileSizeLow;
    return f;
}

static BYTE *integrity_bytes(const wchar_t *path, DWORD *length) {
    HANDLE f = integrity_file(path, 1024 * 1024, length);
    if (f == INVALID_HANDLE_VALUE) return NULL;
    DWORD got = 0;
    BYTE *data = malloc(*length);
    if (!data || !ReadFile(f, data, *length, &got, NULL) || got != *length) {
        free(data);
        data = NULL;
    }
    CloseHandle(f);
    return data;
}

static BOOL integrity_cms(const BYTE *data, DWORD length, const BYTE *sig, DWORD n) {
    const DWORD encoding = X509_ASN_ENCODING | PKCS_7_ASN_ENCODING;
    HRSRC id = FindResourceW(NULL, MAKEINTRESOURCEW(215), RT_RCDATA);
    const void *pin = id ? LockResource(LoadResource(NULL, id)) : NULL;
    if (!pin) return FALSE;
    HCRYPTMSG msg = CryptMsgOpenToDecode(encoding, CMSG_DETACHED_FLAG, 0, 0, NULL, NULL);
    if (!msg) return FALSE;
    DWORD count = 0, cb = sizeof(count);
    BOOL ok = CryptMsgUpdate(msg, sig, n, TRUE) && CryptMsgUpdate(msg, data, length, TRUE) &&
              CryptMsgGetParam(msg, CMSG_SIGNER_COUNT_PARAM, 0, &count, &cb) && count == 1;
    CRYPT_ALGORITHM_IDENTIFIER *alg = NULL;
    if (ok) {
        cb = 0;
        ok = CryptMsgGetParam(msg, CMSG_SIGNER_HASH_ALGORITHM_PARAM, 0, NULL, &cb) &&
             cb >= sizeof(*alg) && cb <= 4096 && (alg = malloc(cb)) != NULL &&
             CryptMsgGetParam(msg, CMSG_SIGNER_HASH_ALGORITHM_PARAM, 0, alg, &cb) &&
             alg->pszObjId && !strcmp(alg->pszObjId, szOID_NIST_sha256);
    }
    free(alg);
    CryptMsgClose(msg);
    if (!ok) return FALSE;
    CRYPT_VERIFY_MESSAGE_PARA params = {sizeof(params)};
    params.dwMsgAndCertEncodingType = encoding;
    PCCERT_CONTEXT signer = NULL;
    ok = CryptVerifyDetachedMessageSignature(&params, 0, sig, n, 1, &data, &length, &signer) &&
         signer && signer->cbCertEncoded == SizeofResource(NULL, id) &&
         !memcmp(signer->pbCertEncoded, pin, signer->cbCertEncoded);
    if (signer) CertFreeCertificateContext(signer);
    return ok;
}

static BOOL integrity_hash(const wchar_t *path, const BYTE expected[32]) {
    DWORD remaining = 0;
    HANDLE f = integrity_file(path, 512 * 1024 * 1024, &remaining);
    if (f == INVALID_HANDLE_VALUE) return FALSE;
    BCRYPT_ALG_HANDLE alg = NULL;
    BCRYPT_HASH_HANDLE hash = NULL;
    BYTE block[32768], digest[32];
    BOOL ok = BCryptOpenAlgorithmProvider(&alg, BCRYPT_SHA256_ALGORITHM, NULL, 0) >= 0 &&
              BCryptCreateHash(alg, &hash, NULL, 0, NULL, 0, 0) >= 0;
    while (ok && remaining) {
        DWORD got = 0;
        ok = ReadFile(f, block, sizeof(block), &got, NULL) && got && got <= remaining &&
             BCryptHashData(hash, block, got, 0) >= 0;
        if (ok) remaining -= got;
    }
    ok = ok && BCryptFinishHash(hash, digest, sizeof(digest), 0) >= 0 &&
         !memcmp(digest, expected, sizeof(digest));
    if (hash) BCryptDestroyHash(hash);
    if (alg) BCryptCloseAlgorithmProvider(alg, 0);
    CloseHandle(f);
    return ok;
}

static BOOL integrity_start(const wchar_t *folder, const wchar_t *exe) {
    Path list, signature;
    if (_wcsicmp(PathFindFileNameW(exe), L"Optimizer.exe") ||
        !pathjoin(list, folder, L"SHA256SUMS.txt") ||
        !pathjoin(signature, folder, L"SHA256SUMS.txt.p7s")) return FALSE;
    DWORD size = 0, n = 0;
    BYTE expected[32];
    BYTE *data = integrity_bytes(list, &size);
    BYTE *sig = integrity_bytes(signature, &n);
    BOOL ok = data && sig && integrity_cms(data, size, sig, n) &&
              manifest_exe(data, size, expected) && integrity_hash(exe, expected);
    free(sig);
    free(data);
    return ok;
}
