// Compile as C17 on any host. Optionally parse a real signed release manifest.
#include "../native/signed_manifest.h"
#include <stdio.h>
#define SUM "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f  "
#define ENTRY SUM "Optimizer.exe"
#define EXPECT(value, text) do { if (manifest_exe((const unsigned char *)(text), sizeof(text)-1, out) != (value)) return __LINE__; } while (0)
int main(int argc, char **argv) {
    unsigned char out[32];
    EXPECT(1, ENTRY);
    for (int i = 0; i < 32; ++i) if (out[i] != i) return __LINE__;
    EXPECT(1, "\xef\xbb\xbf" SUM "docs/file.md\r\n" ENTRY "\r\n");
    EXPECT(0, "");
    EXPECT(0, SUM "file");
    EXPECT(0, ENTRY "\n" ENTRY);
    EXPECT(0, ENTRY "\n" SUM "optimizer.exe");
    EXPECT(0, ENTRY "\n" SUM "foo/../bar");
    EXPECT(0, ENTRY "\n" SUM "C:/x");
    EXPECT(0, ENTRY "\n" SUM "/root");
    EXPECT(0, ENTRY "\n" SUM "docs\\a.");
    EXPECT(0, ENTRY "\0junk");
    EXPECT(0, ENTRY "\n\n");
    EXPECT(0, "x" ENTRY);
    EXPECT(0, "invalid\n" ENTRY);
    EXPECT(0, SUM "Optimizer.ex");
    if (argc == 2) {
        static unsigned char data[1024 * 1024 + 1];
        FILE *fp = fopen(argv[1], "rb");
        if (!fp) return __LINE__;
        size_t size = fread(data, 1, sizeof(data), fp);
        fclose(fp);
        if (!manifest_exe(data, size, out)) return __LINE__;
        for (int i = 0; i < 32; ++i) printf("%02x", out[i]);
        puts("");
    }
    puts("PASS native manifest parser");
    return 0;
}
