/* psf2hex - convert an 8x16 PSF1/PSF2 console font (already gunzipped) into a
 * $readmemh file: 256 glyphs x 16 rows, one byte (hex) per line = 4096 lines.
 * usage: psf2hex font.psf out.hex                                            */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
int main(int argc, char **argv)
{
    if (argc != 3) { fprintf(stderr, "usage: psf2hex font.psf out.hex\n"); return 2; }
    FILE *f = fopen(argv[1], "rb");
    if (!f) { perror(argv[1]); return 1; }
    static unsigned char buf[1 << 20];
    size_t n = fread(buf, 1, sizeof buf, f);
    fclose(f);
    size_t off, glyphs, size;
    if (n > 4 && buf[0] == 0x36 && buf[1] == 0x04) {            /* PSF1 */
        glyphs = (buf[2] & 1) ? 512 : 256; size = buf[3]; off = 4;
    } else if (n > 32 && buf[0] == 0x72 && buf[1] == 0xb5 && buf[2] == 0x4a && buf[3] == 0x86) { /* PSF2 */
        off = buf[8] | (buf[9] << 8) | (buf[10] << 16) | ((size_t)buf[11] << 24);
        glyphs = buf[16] | (buf[17] << 8) | (buf[18] << 16) | ((size_t)buf[19] << 24);
        size = buf[20] | (buf[21] << 8) | (buf[22] << 16) | ((size_t)buf[23] << 24);
        if ((buf[28] | (buf[29] << 8)) != 8) { fprintf(stderr, "width must be 8\n"); return 1; }
    } else { fprintf(stderr, "not a PSF font (did you gunzip it?)\n"); return 1; }
    if (size != 16 || glyphs < 256 || off + 256 * 16 > n) { fprintf(stderr, "need an 8x16 font with >=256 glyphs\n"); return 1; }
    FILE *o = fopen(argv[2], "w");
    if (!o) { perror(argv[2]); return 1; }
    for (int i = 0; i < 256 * 16; i++) fprintf(o, "%02x\n", buf[off + i]);
    fclose(o);
    return 0;
}
