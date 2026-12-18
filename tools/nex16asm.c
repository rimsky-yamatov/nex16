/*
 * nex16asm - two-pass assembler for the Nex16 CPU  (plain C, no dependencies)
 *
 *   usage: nex16asm input.asm -o rom.hex [-s]
 *   output: 2048 lines of 4 hex digits (16-bit little-endian words, 4 KiB image)
 *           suitable for $readmemh.  -s prints the symbol table.
 *
 * syntax:  label:   mnemonic op, op   ; comment
 *   regs   r0..r7 (sp = r7)       segs ds es ss cs
 *   memory [seg:base+disp] [seg:abs] [base]   (seg defaults to ds)
 *   directives .org .word .byte .ascii .asciz .equ .align .space
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <stdint.h>
#include <stdarg.h>

#define IMGSIZE 4096
#define MAXSYM  2048

typedef struct { char name[64]; long val; } Sym;
static Sym syms[MAXSYM];
static int nsym;
static uint8_t image[IMGSIZE];
static int pass, pc, errors, lineno;
static const char *fname;

static void err(const char *fmt, ...)
{
    va_list ap;
    fprintf(stderr, "%s:%d: error: ", fname, lineno);
    va_start(ap, fmt); vfprintf(stderr, fmt, ap); va_end(ap);
    fputc('\n', stderr);
    errors++;
}

/* ---------------------------------------------------------------- symbols */
static Sym *find_sym(const char *n)
{
    for (int i = 0; i < nsym; i++) if (!strcmp(syms[i].name, n)) return &syms[i];
    return NULL;
}
static void def_sym(const char *n, long v)
{
    Sym *s = find_sym(n);
    if (!s) {
        if (nsym >= MAXSYM) { err("too many symbols"); return; }
        s = &syms[nsym++];
        strncpy(s->name, n, 63); s->name[63] = 0;
    }
    s->val = v;
}

/* ------------------------------------------------------------- expressions */
static const char *ep;
static long e_or(void);
static void ws(void) { while (*ep == ' ' || *ep == '\t') ep++; }

