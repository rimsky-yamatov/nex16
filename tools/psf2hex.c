/* psf2hex - convert an 8x16 PSF1/PSF2 console font (already gunzipped) into a
 * $readmemh file: 256 glyphs x 16 rows, one byte (hex) per line = 4096 lines.
 * usage: psf2hex font.psf out.hex                                            */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
