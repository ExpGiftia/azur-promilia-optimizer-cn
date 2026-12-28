#pragma once
#include <stddef.h>
#include <string.h>

/* Parse only the exact signed bytes. No manifest-supplied path is ever opened
   by startup. Product, edition, language and embedded workers live in the PE. */
static int manifest_nibble(unsigned char ch) {
    if (ch >= '0' && ch <= '9') return ch - '0';
    if (ch >= 'A' && ch <= 'F') return ch - 'A' + 10;
    if (ch >= 'a' && ch <= 'f') return ch - 'a' + 10;
    return -1;
}

static int manifest_exe(const unsigned char *p, size_t length, unsigned char digest[32]) {
    if (!p || !length || length > 1024 * 1024 || memchr(p, 0, length)) return 0;
    const unsigned char *end = p + length;
    if (length >= 3 && !memcmp(p, "\xef\xbb\xbf", 3)) p += 3;
    int found = 0;
    while (p < end) {
        const unsigned char *nl = memchr(p, '\n', (size_t)(end - p));
        const unsigned char *stop = nl ? nl : end;
        if (nl && stop > p && stop[-1] == '\r') --stop;
        if (stop - p < 67 || p[64] != ' ' || p[65] != ' ') return 0;
        unsigned char value[32];
        for (int i = 0; i < 32; ++i) {
            int hi = manifest_nibble(p[2*i]), lo = manifest_nibble(p[2*i+1]);
            if (hi < 0 || lo < 0) return 0;
            value[i] = (unsigned char)((hi << 4) | lo);
        }
        const unsigned char *name = p + 66, *part = name;
        for (const unsigned char *s = name; s <= stop; ++s) {
            if (s == stop || *s == '/' || *s == '\\') {
                if (part == s || s[-1] == '.' || s[-1] == ' ') return 0;
                if (s != stop) part = s + 1;
            } else if (*s < 32 || strchr(":*?\"<>|", *s)) return 0;
        }
        if ((size_t)(stop - name) == sizeof("Optimizer.exe") - 1) {
            size_t i = 0;
            while (i < sizeof("Optimizer.exe") - 1 && (name[i] | 32) == "optimizer.exe"[i]) ++i;
            if (i == sizeof("Optimizer.exe") - 1) {
                if (found || memcmp(name, "Optimizer.exe", i)) return 0;
                memcpy(digest, value, 32);
                found = 1;
            }
        }
        p = nl ? nl + 1 : end;
    }
    return found;
}
