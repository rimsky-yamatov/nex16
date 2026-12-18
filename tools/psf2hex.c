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
