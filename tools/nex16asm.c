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

static long e_prim(void)
{
    ws();
    if (*ep == '(') { ep++; long v = e_or(); ws(); if (*ep == ')') ep++; else err("missing ')'"); return v; }
    if (*ep == '-') { ep++; return -e_prim(); }
    if (*ep == '+') { ep++; return  e_prim(); }
    if (*ep == '~') { ep++; return ~e_prim(); }
    if (*ep == '$') { ep++; return pc; }
    if (*ep == '\'') {
        long v = (unsigned char)ep[1];
        if (ep[1] == '\\') { v = ep[2] == 'n' ? 10 : ep[2] == 'r' ? 13 : ep[2] == 't' ? 9 : ep[2] == '0' ? 0 : ep[2]; ep += 4; }
        else ep += 3;
        return v;
    }
    if (isdigit((unsigned char)*ep)) {
        long v = 0;
        if (ep[0] == '0' && (ep[1] == 'x' || ep[1] == 'X')) {
            ep += 2;
            while (isxdigit((unsigned char)*ep)) { v = v * 16 + (isdigit((unsigned char)*ep) ? *ep - '0' : (tolower(*ep) - 'a' + 10)); ep++; }
        } else if (ep[0] == '0' && (ep[1] == 'b' || ep[1] == 'B')) {
            ep += 2;
            while (*ep == '0' || *ep == '1') { v = v * 2 + (*ep - '0'); ep++; }
        } else {
            while (isdigit((unsigned char)*ep)) { v = v * 10 + (*ep - '0'); ep++; }
        }
        return v;
    }
    if (isalpha((unsigned char)*ep) || *ep == '_' || *ep == '.') {
        char n[64]; int k = 0;
        while ((isalnum((unsigned char)*ep) || *ep == '_' || *ep == '.') && k < 63) n[k++] = *ep++;
        n[k] = 0;
        Sym *s = find_sym(n);
        if (s) return s->val;
        if (pass == 2) err("undefined symbol '%s'", n);
        return 0;
    }
    err("bad expression near '%s'", ep);
    if (*ep) ep++;
    return 0;
}
static long e_mul(void)
{
    long v = e_prim();
    for (;;) {
        ws();
        if (*ep == '*') { ep++; v *= e_prim(); }
        else if (*ep == '/') { ep++; long d = e_prim(); v = d ? v / d : 0; }
        else if (*ep == '%') { ep++; long d = e_prim(); v = d ? v % d : 0; }
        else return v;
    }
}
static long e_add(void)
{
    long v = e_mul();
    for (;;) {
        ws();
        if (*ep == '+') { ep++; v += e_mul(); }
        else if (*ep == '-') { ep++; v -= e_mul(); }
        else return v;
    }
}
static long e_shift(void)
{
    long v = e_add();
    for (;;) {
        ws();
        if (ep[0] == '<' && ep[1] == '<') { ep += 2; v <<= e_add(); }
        else if (ep[0] == '>' && ep[1] == '>') { ep += 2; v >>= e_add(); }
        else return v;
    }
}
static long e_and(void) { long v = e_shift(); for (;;) { ws(); if (*ep == '&') { ep++; v &= e_shift(); } else return v; } }
static long e_xor(void) { long v = e_and();   for (;;) { ws(); if (*ep == '^') { ep++; v ^= e_and();   } else return v; } }
static long e_or(void)  { long v = e_xor();   for (;;) { ws(); if (*ep == '|') { ep++; v |= e_xor();   } else return v; } }

static long expr(const char *s)
{
    ep = s;
    long v = e_or();
    ws();
    if (*ep) err("junk after expression: '%s'", ep);
    return v;
}

/* ---------------------------------------------------------------- operands */
static int ieq(const char *a, const char *b) { return strcasecmp(a, b) == 0; }

static int reg_of(const char *s)
{
    if (ieq(s, "sp")) return 7;
    if ((s[0] == 'r' || s[0] == 'R') && s[1] >= '0' && s[1] <= '7' && s[2] == 0) return s[1] - '0';
    return -1;
}
static int seg_of(const char *s)
{
    if (ieq(s, "ds")) return 0;
    if (ieq(s, "es")) return 1;
    if (ieq(s, "ss")) return 2;
    if (ieq(s, "cs")) return 3;
    return -1;
}
static char *trim(char *s)
{
    while (*s == ' ' || *s == '\t') s++;
    char *e = s + strlen(s);
    while (e > s && (e[-1] == ' ' || e[-1] == '\t' || e[-1] == '\r' || e[-1] == '\n')) *--e = 0;
    return s;
}
static int split_ops(char *s, char *ops[], int max)
{
    int n = 0, depth = 0;
    char *start = s;
    s = trim(s);
    if (!*s) return 0;
    start = s;
    for (char *p = s;; p++) {
        if (*p == '[' || *p == '(') depth++;
        else if (*p == ']' || *p == ')') depth--;
        if ((*p == ',' && depth == 0) || *p == 0) {
            int last = (*p == 0);
            *p = 0;
            if (n < max) ops[n++] = trim(start);
            else { err("too many operands"); return n; }
            if (last) break;
            start = p + 1;
        }
    }
    return n;
}

typedef struct { int seg, base, hasdisp; long disp; } Mem;

static int parse_mem(const char *s, Mem *m)
{
    char buf[256];
    size_t n = strlen(s);
    if (n < 2 || s[0] != '[' || s[n - 1] != ']') return 0;
    memcpy(buf, s + 1, n - 2); buf[n - 2] = 0;
    char *p = trim(buf);
    m->seg = 0; m->base = -1; m->hasdisp = 0; m->disp = 0;
    if (isalpha((unsigned char)p[0]) && isalpha((unsigned char)p[1]) && p[2] == ':') {
        char sn[3] = { p[0], p[1], 0 };
        int sg = seg_of(sn);
        if (sg >= 0) { m->seg = sg; p = trim(p + 3); }
    }
    char tok[64]; int k = 0; char *q = p;
    while ((isalnum((unsigned char)*q) || *q == '_' || *q == '.') && k < 63) tok[k++] = *q++;
    tok[k] = 0;
    int r = k ? reg_of(tok) : -1;
    if (r >= 0) {
        m->base = r;
        q = trim(q);
        if (*q == '+') { m->hasdisp = 1; m->disp = expr(trim(q + 1)); }
        else if (*q == '-') { m->hasdisp = 1; m->disp = expr(q); }
        else if (*q) { err("bad memory operand '%s'", s); }
    } else {
        m->hasdisp = 1; m->disp = expr(p);
    }
    return 1;
}

/* ------------------------------------------------------------------ output */
static void put_byte(int b)
{
    if (pc < 0 || pc >= IMGSIZE) { if (pass == 2) err("address 0x%x outside 4 KiB image", pc); pc++; return; }
    image[pc++] = (uint8_t)b;
}
static void put_word(long w) { put_byte((int)(w & 0xFF)); put_byte((int)((w >> 8) & 0xFF)); }

/* --------------------------------------------------------------- mnemonics */
static const struct { const char *n; int f; } alu_tab[] = {
    {"mov",0x00},{"add",0x01},{"adc",0x02},{"sub",0x03},{"sbc",0x04},{"and",0x05},{"or",0x06},{"xor",0x07},
    {"cmp",0x08},{"test",0x09},{"shl",0x0A},{"shr",0x0B},{"sar",0x0C},{"rol",0x0D},{"ror",0x0E},{"not",0x0F},
    {"neg",0x10},{"mul",0x11},{"mulh",0x12},{"mulhs",0x13},{"div",0x14},{"mod",0x15},{"swap",0x16},
    {"extb",0x17},{"zextb",0x18},{NULL,0}
};
static const struct { const char *n; int cc; } br_tab[] = {
    {"bra",0},{"beq",1},{"bz",1},{"bne",2},{"bnz",2},{"bcs",3},{"bc",3},{"blo",3},{"bcc",4},{"bnc",4},{"bhs",4},
    {"bmi",5},{"bpl",6},{"bvs",7},{"bvc",8},{"blt",9},{"bge",10},{"bgt",11},{"ble",12},{"bhi",13},{"bls",14},
    {"djnz",15},{NULL,0}
};
static const struct { const char *n; int w; } fixed_tab[] = {
    {"ret",0x7400},{"reti",0x7500},{"retf",0x7800},{"nop",0x7A00},{"hlt",0x7A01},{"ei",0x7A02},{"di",0x7A03},
    {"pushf",0x7B00},{"popf",0x7B01},
    {"ldir",0xD000},{"ldirb",0xD001},{"fill",0xD002},{"fillb",0xD003},{"lddr",0xD004},{"lddrb",0xD005},{NULL,0}
};

static int need(int n, int have, const char *m)
{
    if (n != have) { err("'%s' needs %d operand(s)", m, n); return 0; }
    return 1;
}
static int need_reg(const char *s)
{
    int r = reg_of(s);
    if (r < 0) err("register expected, got '%s'", s);
    return r < 0 ? 0 : r;
}

static void assemble_insn(const char *m, int nop_, char *ops[])
{
    /* fixed (no operand) */
    for (int i = 0; fixed_tab[i].n; i++)
        if (ieq(m, fixed_tab[i].n)) { if (need(0, nop_, m)) put_word(fixed_tab[i].w); else put_word(0x7A00); return; }

    /* ALU */
    for (int i = 0; alu_tab[i].n; i++) {
        if (!ieq(m, alu_tab[i].n)) continue;
        int f = alu_tab[i].f;
        if (nop_ < 1 || nop_ > 2) { err("'%s' needs 1 or 2 operands", m); put_word(0); return; }
        int rd = need_reg(ops[0]);
        if (nop_ == 1) { put_word((rd << 9) | (rd << 6) | f); return; }
        int rs = reg_of(ops[1]);
        if (rs >= 0) put_word((rd << 9) | (rs << 6) | f);
        else { put_word(0x1000 | (rd << 9) | f); put_word(expr(ops[1])); }
        return;
    }

    /* quick ops */
    if (ieq(m, "movq") || ieq(m, "addq")) {
        if (!need(2, nop_, m)) { put_word(0); return; }
        int rd = need_reg(ops[0]);
        long v = expr(ops[1]);
        if (pass == 2 && (v < -256 || v > 255)) err("%s immediate %ld out of range -256..255", m, v);
        put_word(((ieq(m, "movq") ? 2 : 3) << 12) | (rd << 9) | (v & 0x1FF));
        return;
    }
    if (ieq(m, "inc") || ieq(m, "dec") || ieq(m, "clr")) {
        if (!need(1, nop_, m)) { put_word(0); return; }
        int rd = need_reg(ops[0]);
        if (ieq(m, "clr")) put_word(0x2000 | (rd << 9));
        else put_word(0x3000 | (rd << 9) | (ieq(m, "inc") ? 1 : 0x1FF));
        return;
    }

    /* load / store */
    int ld = ieq(m, "ld") || ieq(m, "ldb") || ieq(m, "ldbs");
    int st = ieq(m, "st") || ieq(m, "stb");
    if (ld || st) {
        if (!need(2, nop_, m)) { put_word(0); return; }
        Mem mm; int rd;
        int byte = ieq(m, "ldb") || ieq(m, "ldbs") || ieq(m, "stb");
        int sx = ieq(m, "ldbs");
        if (ld) { rd = need_reg(ops[0]); if (!parse_mem(ops[1], &mm)) { err("memory operand expected"); return; } }
        else    { rd = need_reg(ops[1]); if (!parse_mem(ops[0], &mm)) { err("memory operand expected"); return; } }
        int w = ((ld ? 4 : 5) << 12) | (rd << 9) | ((mm.base < 0 ? 0 : mm.base) << 6) | (mm.seg << 4) |
                (byte << 3) | (sx << 2) | (mm.hasdisp << 1) | (mm.base < 0);
        put_word(w);
        if (mm.hasdisp) put_word(mm.disp);
        return;
    }

    /* branches */
    for (int i = 0; br_tab[i].n; i++) {
        if (!ieq(m, br_tab[i].n)) continue;
        if (!need(1, nop_, m)) { put_word(0); return; }
        long t = expr(ops[0]);
        long d = t - (pc + 2);
        if (pass == 2) {
            if (d & 1) err("branch target 0x%lx is odd", t);
            if (d / 2 < -128 || d / 2 > 127) err("branch to 0x%lx out of range (use jmp)", t);
        }
        put_word(0x6000 | (br_tab[i].cc << 8) | ((d / 2) & 0xFF));
        return;
    }

    /* jumps / calls */
    if (ieq(m, "jmp") || ieq(m, "call")) {
        if (!need(1, nop_, m)) { put_word(0); return; }
        int c = ieq(m, "call");
        int r = reg_of(ops[0]);
        if (r >= 0) put_word(0x7100 | (c << 9) | r);
        else { put_word(0x7000 | (c << 9)); put_word(expr(ops[0])); }
        return;
    }
    if (ieq(m, "jmpf") || ieq(m, "callf")) {
        if (!need(2, nop_, m)) { put_word(0); return; }
        put_word(ieq(m, "jmpf") ? 0x7600 : 0x7700);
        put_word(expr(ops[1]));      /* offset */
        put_word(expr(ops[0]));      /* segment */
        return;
    }
    if (ieq(m, "int")) {
        if (!need(1, nop_, m)) { put_word(0); return; }
        long v = expr(ops[0]);
        if (pass == 2 && (v < 0 || v > 255)) err("int number out of range");
        put_word(0x7900 | (v & 0xFF));
        return;
    }
    if (ieq(m, "wseg") || ieq(m, "rseg")) {
        if (!need(2, nop_, m)) { put_word(0); return; }
        int w = ieq(m, "rseg");
        int sg = seg_of(ops[w ? 1 : 0]), r = reg_of(ops[w ? 0 : 1]);
        if (sg < 0 || r < 0) { err("%s: bad operands", m); put_word(0); return; }
        put_word(0x7C00 | (sg << 4) | (w << 3) | r);
        return;
    }

    /* stack */
    if (ieq(m, "push") || ieq(m, "pop")) {
        if (!need(1, nop_, m)) { put_word(0); return; }
        int rd = need_reg(ops[0]);
        put_word(0x8000 | (ieq(m, "pop") ? 0x100 : 0) | (rd << 9));
        return;
    }

    /* I/O */
    if (ieq(m, "in") || ieq(m, "out")) {
        if (!need(2, nop_, m)) { put_word(0); return; }
        int out = ieq(m, "out");
        const char *port = ops[out ? 0 : 1];
        int rd = need_reg(ops[out ? 1 : 0]);
        size_t n = strlen(port);
        if (n < 2 || port[0] != '[' || port[n - 1] != ']') { err("port operand must be [reg] or [number]"); return; }
        char buf[128]; memcpy(buf, port + 1, n - 2); buf[n - 2] = 0;
        char *p = trim(buf);
        int rs = reg_of(p);
        if (rs >= 0) put_word(0x9000 | (rd << 9) | (rs << 6) | (out << 5));
        else { put_word(0x9000 | (rd << 9) | (out << 5) | 0x10); put_word(expr(p)); }
        return;
    }

    /* bit operations */
    {
        int op = ieq(m, "btst") ? 0 : ieq(m, "bset") ? 1 : ieq(m, "bclr") ? 2 : ieq(m, "bchg") ? 3 : -1;
        if (op >= 0) {
            if (!need(2, nop_, m)) { put_word(0); return; }
            int rd = need_reg(ops[0]);
            long n = expr(ops[1]);
            if (pass == 2 && (n < 0 || n > 15)) err("bit number out of range");
            put_word(0xA000 | (rd << 9) | (op << 7) | (n & 15));
            return;
        }
    }

    err("unknown mnemonic '%s'", m);
}

/* --------------------------------------------------------------- directives */
static void directive(const char *d, char *rest)
{
    if (ieq(d, ".org")) { pc = (int)expr(trim(rest)); return; }
    if (ieq(d, ".align")) { long a = expr(trim(rest)); if (a > 0) while (pc % a) put_byte(0); return; }
    if (ieq(d, ".space")) { long n = expr(trim(rest)); while (n-- > 0) put_byte(0); return; }
    if (ieq(d, ".equ")) {
        char *ops[2];
        int n = split_ops(rest, ops, 2);
        if (n != 2) { err(".equ name, value"); return; }
        def_sym(ops[0], expr(ops[1]));
        return;
    }
    if (ieq(d, ".word") || ieq(d, ".byte")) {
        char *ops[32];
        int n = split_ops(rest, ops, 32);
        for (int i = 0; i < n; i++) {
            if (ieq(d, ".word")) put_word(expr(ops[i])); else put_byte((int)expr(ops[i]));
        }
        return;
    }
    if (ieq(d, ".ascii") || ieq(d, ".asciz")) {
        char *p = trim(rest);
        if (*p != '"') { err("string expected"); return; }
        p++;
        while (*p && *p != '"') {
            int c = (unsigned char)*p++;
            if (c == '\\') {
                c = *p++;
                c = c == 'n' ? 10 : c == 'r' ? 13 : c == 't' ? 9 : c == '0' ? 0 : c;
            }
            put_byte(c);
        }
        if (ieq(d, ".asciz")) put_byte(0);
        return;
    }
    err("unknown directive '%s'", d);
}

static void do_line(char *line)
{
    /* strip comment (not inside a string) */
    int instr = 0;
    for (char *p = line; *p; p++) {
        if (*p == '"') instr = !instr;
        if (*p == '\'' && !instr && p[1] && p[2] == '\'') { p += 2; continue; }
        if (*p == ';' && !instr) { *p = 0; break; }
    }
    char *p = trim(line);
    /* labels */
    for (;;) {
        char *q = p; int k = 0;
        while ((isalnum((unsigned char)*q) || *q == '_' || *q == '.') && k < 63) { q++; k++; }
        char *r = q;
        while (*r == ' ' || *r == '\t') r++;
        if (k > 0 && *r == ':' && !isdigit((unsigned char)p[0])) {
            char name[64]; memcpy(name, p, k); name[k] = 0;
            def_sym(name, pc);
            p = trim(r + 1);
        } else break;
    }
    if (!*p) return;
    char *sp = p;
    while (*sp && *sp != ' ' && *sp != '\t') sp++;
    char mn[32];
    size_t ml = (size_t)(sp - p);
    if (ml >= sizeof mn) { err("mnemonic too long"); return; }
    memcpy(mn, p, ml); mn[ml] = 0;
    char *rest = sp;
    if (mn[0] == '.') { directive(mn, rest); return; }
    char *ops[4];
    int n = split_ops(rest, ops, 4);
    assemble_insn(mn, n, ops);
}

int main(int argc, char **argv)
{
    const char *in = NULL, *out = NULL; int dump = 0;
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "-o") && i + 1 < argc) out = argv[++i];
        else if (!strcmp(argv[i], "-s")) dump = 1;
        else in = argv[i];
    }
    if (!in || !out) { fprintf(stderr, "usage: nex16asm input.asm -o rom.hex [-s]\n"); return 2; }
    FILE *f = fopen(in, "r");
    if (!f) { perror(in); return 1; }
    fname = in;
    static char text[1 << 20];
    size_t len = fread(text, 1, sizeof text - 1, f);
    text[len] = 0; fclose(f);

    for (pass = 1; pass <= 2; pass++) {
        pc = 0; lineno = 0;
        char *cur = text;
        while (*cur) {
            char *nl = strchr(cur, '\n');
            char line[1024];
            size_t l = nl ? (size_t)(nl - cur) : strlen(cur);
            if (l >= sizeof line) l = sizeof line - 1;
            memcpy(line, cur, l); line[l] = 0;
            lineno++;
            do_line(line);
            if (!nl) break;
            cur = nl + 1;
        }
        if (errors) break;
    }
    if (errors) { fprintf(stderr, "%d error(s)\n", errors); return 1; }

    FILE *o = fopen(out, "w");
    if (!o) { perror(out); return 1; }
    for (int i = 0; i < IMGSIZE; i += 2) fprintf(o, "%02x%02x\n", image[i + 1], image[i]);
    fclose(o);
    if (dump) for (int i = 0; i < nsym; i++) printf("%-24s %04lx\n", syms[i].name, syms[i].val & 0xFFFF);
    return 0;
}
