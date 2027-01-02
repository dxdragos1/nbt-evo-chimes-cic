/* chmpdc 1.1 - NBT Evo Chimes for CIC. Reads the boot image of THIS CIC and prepares, in files, the same
   image with the G-series PDC sounds. It never writes to the flash: chm.sh writes the files it makes (its proven order).
     chmpdc IMG RAW SHOWN WAVDIR OUTDIR
   IMG    the boot image partition (/dev/fs0p2): image 1 at its start
   RAW    the whole flash (/dev/fs0): another whole image (the emergency image) must be there besides image 1
   SHOWN  the start picture this CIC shows (/etc/splash.png): it must be one of etc/splash_wide.png and
          etc/splash_narrow.png of image 1, byte for byte; the OTHER one is never shown on this CIC. That one becomes a
          black picture of the same size and dimensions, and the 8 G sounds go into its padding chunk "prVt".
   WAVDIR the 8 G-series PDCBeep*.wav
   OUTDIR gets SIG4 FF4 M0 MR (the image as it is now), O0 G0 GR (the new image with the original and with the G PDC
          sounds; O and G differ only in 8 directory entries, inside the first 256 KB) and HEAD (the bytes written).
   Exit 0: everything made and checked. Anything else: refused (the reason is printed), the files must not be used.
   Every step is checked again from the result: the new images are unpacked as the CIC unpacks them and compared byte
   for byte, every check sum of the CIC is computed, and the files are read back. */
typedef unsigned char u8;
typedef unsigned short u16;
typedef unsigned int u32;

extern int open(const char *, int, ...);
extern int close(int);
extern int read(int, void *, u32);
extern int write(int, const void *, u32);
extern int lseek(int, int, int);
extern int fsync(int);
extern void *malloc(unsigned long);
extern void free(void *);
extern int snprintf(char *, unsigned long, const char *, ...);

#ifndef VIEW
#define VIEW 1
#endif
/* Compiler Explorer shows at most 5000 lines: the program is compiled once per view, each view shows one part */
#if VIEW == 1
#define P1 __attribute__((section(".p1,\"ax\",@progbits !")))
#define P0FLAGS "\"ax\""
#else
#define P1 __attribute__((section(".p1,\"a\",@progbits !")))
#define P0FLAGS "\"a\""
#endif
#if VIEW == 2
#define P2 __attribute__((section(".p2,\"ax\",@progbits !")))
#else
#define P2 __attribute__((section(".p2,\"a\",@progbits !")))
#endif
#if VIEW == 4
#define P3 __attribute__((section(".p3,\"ax\",@progbits !")))
#else
#define P3 __attribute__((section(".p3,\"a\",@progbits !")))
#endif
#if VIEW == 3
#define ZZFLAGS "\"ax\""
#else
#define ZZFLAGS "\"a\""
#endif
__asm__("	.section .zz," ZZFLAGS ",@progbits\n	.short 0x0009\n	.text\n");

#define SIG 0x00ff7eebu      /* start signature of a boot image */
#define UNIT 0x40000u        /* erase unit of the flash; the first one holds every byte that differs between O and G */
#define MAXHEAD 0x01000000u
#define MAXB 1024            /* LZO blocks */
#define SCR 0x100000u        /* the biggest unpacked block allowed */
#define MAXWAV 0x40000u
#define NW 8

static char lb[640], path[400];
#define SAY(...) do { int k_ = snprintf(lb, sizeof lb, __VA_ARGS__); if (k_ > 0) write(1, lb, k_ < (int)sizeof lb ? (u32)k_ : sizeof lb - 1); } while (0)
#define NO(...) do { SAY("REFUSED: " __VA_ARGS__); return 1; } while (0)

/* ---------------------------------------------------------------- bytes */

P1 static u32 le32(const u8 *p) { return p[0] | p[1] << 8 | p[2] << 16 | (u32)p[3] << 24; }
P1 static u32 le16(const u8 *p) { return p[0] | p[1] << 8; }
P1 static u32 be32(const u8 *p) { return (u32)p[0] << 24 | p[1] << 16 | p[2] << 8 | p[3]; }
P1 static void put32(u8 *p, u32 v) { p[0] = (u8)v; p[1] = (u8)(v >> 8); p[2] = (u8)(v >> 16); p[3] = (u8)(v >> 24); }
P1 static void pbe32(u8 *p, u32 v) { p[0] = (u8)(v >> 24); p[1] = (u8)(v >> 16); p[2] = (u8)(v >> 8); p[3] = (u8)v; }
P1 static void cpy(u8 *d, const u8 *s, u32 n) { while (n--) *d++ = *s++; }
P1 static void fill(u8 *d, u8 v, u32 n) { while (n--) *d++ = v; }
P1 static int same(const u8 *a, const u8 *b, u32 n) { while (n--) if (*a++ != *b++) return 0; return 1; }
P1 static u32 sum32(const u8 *p, u32 n) { u32 s = 0; while (n >= 4) { s += le32(p); p += 4; n -= 4; } return s; }
P1 static int streq(const char *a, const char *b) { while (*a && *a == *b) { a++; b++; } return *a == *b; }

static u32 crct[256];
P1 static void crc_init(void)
{
    u32 i, c, k;
    for (i = 0; i < 256; i++) { c = i; for (k = 0; k < 8; k++) c = (c & 1) ? 0xEDB88320u ^ (c >> 1) : c >> 1; crct[i] = c; }
}
P1 static u32 crc(const u8 *p, u32 n) { u32 x = 0xffffffffu; while (n--) x = crct[(x ^ *p++) & 255] ^ (x >> 8); return x ^ 0xffffffffu; }

/* ---------------------------------------------------------------- files */

P1 static int read_at(int fd, u32 at, u8 *p, u32 n)
{
    if ((u32)lseek(fd, (int)at, 0) != at) return -1;
    while (n) { int k = read(fd, p, n > 0x10000 ? 0x10000 : n); if (k <= 0) return -1; p += k; n -= (u32)k; }
    return 0;
}

/* a whole file of 1..max bytes; 0: none */
P1 static u8 *load(const char *f, u32 max, u32 *len)
{
    int fd = open(f, 0), n;
    u8 *b = 0;
    if (fd < 0) return 0;
    n = lseek(fd, 0, 2);
    if (n > 0 && (u32)n <= max && (b = malloc((u32)n + 4)) != 0 && read_at(fd, 0, b, (u32)n) != 0) { free(b); b = 0; }
    close(fd);
    *len = n > 0 ? (u32)n : 0;
    return b;
}

static u8 back[0x10000];
/* written, made durable, read back and compared */
P1 static int save(const char *dir, const char *name, const u8 *p, u32 n)
{
    int fd, k;
    u32 i, m;
    snprintf(path, sizeof path, "%s/%s", dir, name);
    fd = open(path, 0x302, 0644);
    if (fd < 0) return -1;
    for (i = 0; i < n; i += m) { m = n - i > 0x10000 ? 0x10000 : n - i; if (write(fd, p + i, m) != (int)m) { close(fd); return -1; } }
    k = fsync(fd);
    close(fd);
    if (k != 0) return -1;
    if ((fd = open(path, 0)) < 0) return -1;
    if (lseek(fd, 0, 2) != (int)n) { close(fd); return -1; }
    for (i = 0; i < n; i += m) {
        m = n - i > sizeof back ? sizeof back : n - i;
        if (read_at(fd, i, back, m) != 0 || !same(back, p + i, m)) { close(fd); return -1; }
    }
    close(fd);
    return 0;
}

/* ---------------------------------------------------------------- LZO1X, as the start code of the CIC unpacks it */

/* one stream of n bytes into o (at most cap): the length made, -1: broken, or it does not end exactly at its last byte */
P1 static int unlzo(const u8 *a, u32 n, u8 *o, u32 cap)
{
    u32 ip = 0, op = 0, t = 0, i, mp, len;
    int st = 0; /* 0 loop, 1 after the first literal run, 2 match, 3 match done, 4 literals after a match */
#define NEED(k) do { if (ip + (k) > n) return -1; } while (0)
#define LIT(k) do { NEED(k); if (op + (k) > cap) return -1; for (i = 0; i < (k); i++) o[op++] = a[ip++]; } while (0)
#define COPY(from, k) do { if ((from) >= op || op + (k) > cap) return -1; for (i = 0; i < (k); i++) { o[op] = o[(from) + i]; op++; } } while (0)
#define EXT(base) do { NEED(1); while (a[ip] == 0) { t += 255; ip++; NEED(1); } t += (base) + a[ip++]; } while (0)
    NEED(3);
    if (a[0] > 17) {
        t = a[ip++] - 17u;
        if (t < 4) st = 4;
        else { LIT(t); st = 1; }
    }
    for (;;) {
        switch (st) {
        case 0:
            NEED(1); t = a[ip++];
            if (t >= 16) { st = 2; break; }
            if (t == 0) EXT(15);
            LIT(t + 3);
            st = 1;
            break;
        case 1:
            NEED(1); t = a[ip++];
            if (t >= 16) { st = 2; break; }
            NEED(1);
            len = (t >> 2) + ((u32)a[ip++] << 2) + 1 + 0x0800;
            if (len > op) return -1;
            mp = op - len; COPY(mp, 3u);
            st = 3;
            break;
        case 2:
            if (t >= 64) {
                NEED(1);
                len = 1 + ((t >> 2) & 7) + ((u32)a[ip++] << 3);
                if (len > op) return -1;
                mp = op - len; t = (t >> 5) - 1; COPY(mp, t + 2);
                st = 3;
                break;
            } else if (t >= 32) {
                t &= 31;
                if (t == 0) EXT(31);
                NEED(2);
                len = 1 + (le16(a + ip) >> 2); ip += 2;
                if (len > op) return -1;
                mp = op - len;
            } else if (t >= 16) {
                len = (t & 8) << 11;
                t &= 7;
                if (t == 0) EXT(7);
                NEED(2);
                len += le16(a + ip) >> 2; ip += 2;
                if (len == 0) return ip == n ? (int)op : -1; /* the end marker */
                len += 0x4000;
                if (len > op) return -1;
                mp = op - len;
            } else {
                NEED(1);
                len = 1 + (t >> 2) + ((u32)a[ip++] << 2);
                if (len > op) return -1;
                mp = op - len; COPY(mp, 2u);
                st = 3;
                break;
            }
            COPY(mp, t + 2);
            st = 3;
            break;
        case 3:
            t = a[ip - 2] & 3u;
            st = t == 0 ? 0 : 4;
            break;
        default:
            LIT(t);
            NEED(1); t = a[ip++];
            st = 2;
            break;
        }
    }
#undef NEED
#undef LIT
#undef COPY
#undef EXT
}

/* LZO1X encoder, with a range [la,lb) that is always sent as literal bytes, never used as the source of a match, and
   never put into the hash chains: two inputs that differ only inside it give streams of the same length that differ
   only in those literals. lp[q-la] = where the byte q went in the stream. */
#define HB 15
static int hh[1 << HB];
static u8 *zo; static u32 zn, zcap, la, lbnd; static int zbad, *lp;
#define EMIT(x) do { if (zn < zcap) zo[zn++] = (u8)(x); else zbad = 1; } while (0)

P1 static u32 hash(const u8 *p) { return (le32(p) * 2654435761u) >> (32 - HB); }

P1 static void lits(const u8 *s, u32 lit, u32 n, int *last)
{
    u32 i, r, q;
    if (!n) return;
    if (*last < 0 && n <= 3) EMIT(17 + n);
    else if (*last >= 0 && n <= 3) zo[*last] |= (u8)n;
    else if (n <= 18) EMIT(n - 3);
    else { EMIT(0); r = n - 18; while (r > 255) { EMIT(0); r -= 255; } EMIT(r); }
    for (i = 0; i < n; i++) { q = lit + i; if (lp && q >= la && q < lbnd) lp[q - la] = (int)zn; EMIT(s[q]); }
}

/* s[off, off+len) into out (cap bytes); prev: len ints. The length, -1: out too small */
P1 static int enc(const u8 *s, u32 off, u32 len, u32 a, u32 b, u8 *out, u32 cap, int *lpos, int *prev)
{
    u32 end = off + len, ip = off, lit = off, i, k, maxl, best, bd, d, lim, l, ln, D, r;
    int last = -1, c, depth;
    zo = out; zn = 0; zcap = cap; zbad = 0; lp = lpos; la = a; lbnd = b;
    for (i = 0; i < (1u << HB); i++) hh[i] = -1;
#define INSERT(p) do { u32 p_ = (p); if (p_ + 3 < end && !(p_ + 3 >= a && p_ < b)) { u32 h_ = hash(s + p_); prev[p_ - off] = hh[h_]; hh[h_] = (int)p_; } } while (0)
    while (ip + 3 < end) {
        if (ip >= a && ip < b) { ip++; continue; }
        maxl = end - ip;
        if (ip < a && a - ip < maxl) maxl = a - ip;
        best = 0; bd = 0; depth = 0;
        c = hh[hash(s + ip)];
        while (c >= 0 && depth++ < 256) {
            d = ip - (u32)c;
            if (d > 0xBFFF) break;
            lim = maxl;
            if ((u32)c < a && (u32)c + lim > a) lim = a - (u32)c;
            if (lim > best && s[(u32)c + best] == s[ip + best]) {
                l = 0;
                while (l < lim && s[(u32)c + l] == s[ip + l]) l++;
                if (l > best || (l == best && d < bd)) { best = l; bd = d; if (l == maxl) break; }
            }
            c = prev[(u32)c - off];
        }
        if (best >= 4 && !(bd > 0x4000 && best < 5)) {
            lits(s, lit, ip - lit, &last);
            ln = best;
            if (bd <= 0x4000) {
                D = bd - 1;
                if (ln <= 33) EMIT(32 | (ln - 2));
                else { EMIT(32); r = ln - 33; while (r > 255) { EMIT(0); r -= 255; } EMIT(r); }
                EMIT((D & 63) << 2); EMIT(D >> 6);
            } else {
                D = bd - 0x4000;
                k = (D >> 14) & 1; D &= 0x3fff;
                if (ln <= 9) EMIT(16 | k << 3 | (ln - 2));
                else { EMIT(16 | k << 3); r = ln - 9; while (r > 255) { EMIT(0); r -= 255; } EMIT(r); }
                EMIT((D & 63) << 2); EMIT(D >> 6);
            }
            last = (int)zn - 2;
            for (k = 0; k < ln; k++) INSERT(ip + k);
            ip += ln;
            lit = ip;
        } else {
            INSERT(ip);
            ip++;
        }
    }
#undef INSERT
    lits(s, lit, end - lit, &last);
    EMIT(0x11); EMIT(0); EMIT(0);
    return zbad ? -1 : (int)zn;
}

/* ---------------------------------------------------------------- the boot image */

static u8 *img, *ifs, *scr, *outo, *outg, *g0, *z0o, *z0g, *zk[MAXB];
static int *prev, *lpo, *lpg;
static u32 head, startup, stored, isz, nb, send_, bat[MAXB], blen[MAXB], bdec[MAXB], bdl[MAXB], zkl[MAXB];

static const char *const names[NW] = { "PDCBeep.wav", "PDCBeepStart.wav", "PDCBeepLoop.wav", "PDCBeepEnd.wav",
    "PDCBeepRear.wav", "PDCBeepRearStart.wav", "PDCBeepRearLoop.wav", "PDCBeepRearEnd.wav" };
static const char wide[] = "etc/splash_wide.png", narrow[] = "etc/splash_narrow.png";
static u32 wdir[NW], woff[NW], wsz[NW], noff[NW], nsz[NW];
static u8 *wav[NW];
static u32 wn[NW];

/* the blocks of a stored image: [BE u16 length][LZO stream] ... length 0. 0: all unpack; -1: broken */
P2 static int blocks(const u8 *b, u32 st, u32 *count, u32 *dec, u32 *end)
{
    u32 p = st, n = 0, total = 0, len;
    int k;
    for (;;) {
        if (p + 2 > stored - 4) return -1;
        len = (u32)b[p] << 8 | b[p + 1];
        if (len == 0) break;
        if (n >= MAXB || p + 2 + len > stored - 4) return -1;
        k = unlzo(b + p + 2, len, scr, SCR);
        if (k <= 0) return -1;
        bat[n] = p; blen[n] = len; bdec[n] = total; bdl[n] = (u32)k;
        total += (u32)k; p += 2 + len; n++;
    }
    *count = n; *dec = total; *end = p + 2;
    return 0;
}

/* the directory entry of a file of the image file system: its position, 0: none */
P2 static u32 dirent(const char *name)
{
    u32 hds = le32(ifs + 12), p = le32(ifs + 16), sz, e;
    if (hds > isz || p >= hds) return 0;
    while (p + 2 <= hds) {
        sz = le16(ifs + p);
        if (sz == 0) break;
        if (sz < 24 || p + sz > hds) return 0;
        if ((le32(ifs + p + 8) & 0xF000) == 0x8000 && sz >= 34) {
            for (e = p + 32; e < p + sz && ifs[e]; e++) ;
            if (e < p + sz && streq((const char *)ifs + p + 32, name)) return p;
        }
        p += sz;
    }
    return 0;
}

P2 static int file_of(const char *name, u32 *d, u32 *off, u32 *size)
{
    *d = dirent(name);
    if (!*d) return -1;
    *off = le32(ifs + *d + 24); *size = le32(ifs + *d + 28);
    if (*off < le32(ifs + 12) || *off > isz || *size > isz - *off) return -1;
    return 0;
}

/* a PNG of n bytes: 0 = good (IHDR first, every CRC right, IEND at its end), 2 = it has our chunk already, -1 = not so.
   pad: 1 = the PNG may be shorter than n when only zeros follow it (a start picture changed by the owner, filled up to the
   old size); 3 is given back then */
P3 static int png_ok(const u8 *p, u32 n, int pad)
{
    static const u8 sig[8] = { 0x89, 'P', 'N', 'G', 13, 10, 26, 10 };
    u32 q = 8, len, first = 1;
    if (n < 8 + 25 + 12 || !same(p, sig, 8)) return -1;
    for (;;) {
        if (q + 12 > n) return -1;
        len = be32(p + q);
        if (len > n - q - 12) return -1;
        if (crc(p + q + 4, 4 + len) != be32(p + q + 8 + len)) return -1;
        if (first && (len != 13 || !same(p + q + 4, (const u8 *)"IHDR", 4))) return -1;
        first = 0;
        if (same(p + q + 4, (const u8 *)"prVt", 4)) return 2;
        if (same(p + q + 4, (const u8 *)"IEND", 4)) {
            q += 12 + len;
            if (q == n) return 0;
            if (!pad) return -1;
            while (q < n) if (p[q++]) return -1;
            return 3;
        }
        q += 12 + len;
    }
}

/* ---- a black picture: RGB, 8 bit, one fixed Huffman deflate block of zeros (a literal, then matches of 258 at distance 1) */
static u8 *bp; static u32 bn, bcap, bbuf, bbits;
P2 static void bits(u32 v, u32 n) { bbuf |= v << bbits; bbits += n; while (bbits >= 8) { if (bn < bcap) bp[bn] = (u8)bbuf; bn++; bbuf >>= 8; bbits -= 8; } }
P2 static void code(u32 c, u32 n) { u32 r = 0, i; for (i = 0; i < n; i++) r |= ((c >> i) & 1) << (n - 1 - i); bits(r, n); } /* Huffman codes go MSB first */

/* the zlib stream of n zeros at o (cap bytes): its length, 0: too long */
P2 static u32 zeros(u8 *o, u32 cap, u32 n)
{
    u32 r = n - 1, s2 = n;
    bp = o; bn = 0; bcap = cap; bbuf = 0; bbits = 0;
    bits(0x78, 8); bits(0x01, 8);
    bits(1, 1); bits(1, 2);               /* the last block, fixed Huffman codes */
    code(0x30, 8);                          /* literal 0 */
    while (r >= 258) { code(0xC5, 8); code(0, 5); r -= 258; } /* length 258 (code 285), distance 1 (code 0) */
    while (r) { code(0x30, 8); r--; }
    code(0, 7);                             /* end of the block */
    if (bbits) bits(0, 8 - bbits);
    while (s2 >= 65521) s2 -= 65521;
    bits(s2 >> 8, 8); bits(s2 & 255, 8); bits(0, 8); bits(1, 8); /* Adler-32: s1 stays 1, s2 = n */
    return bn <= cap ? bn : 0;
}

P2 static u32 chunk(u8 *o, const char *type, const u8 *data, u32 len) /* data 0: it is at o + 8 already */
{
    pbe32(o, len);
    cpy(o + 4, (const u8 *)type, 4);
    if (data) cpy(o + 8, data, len);
    pbe32(o + 8 + len, crc(o + 4, 4 + len));
    return 12 + len;
}

/* the picture at ifs[po, po+ps) becomes black, same width and height, same size; the G sounds go into its prVt chunk */
P2 static int new_picture(u32 po, u32 ps)
{
    u8 *t = malloc(ps + 16), ih[13];
    u32 w = be32(ifs + po + 16), h = be32(ifs + po + 20), raw, zl, q, padat, padlen, put, k, need = 0;
    if (!t) NO("no memory for the picture\n");
    if (w == 0 || h == 0 || w > 4096 || h > 4096) { free(t); NO("picture size %ux%u\n", w, h); }
    fill(t, 0, ps + 16);
    raw = h * (1 + 3 * w);
    cpy(t, ifs + po, 8);                                     /* the PNG signature */
    cpy(ih, ifs + po + 16, 8); ih[8] = 8; ih[9] = 2; ih[10] = 0; ih[11] = 0; ih[12] = 0;
    q = 8 + chunk(t + 8, "IHDR", ih, 13);
    zl = zeros(t + q + 8, ps > q + 8 ? ps - q - 8 : 0, raw);
    if (!zl || q + 12 + zl + 12 + 12 > ps) { free(t); NO("the black picture does not fit\n"); }
    q += chunk(t + q, "IDAT", 0, zl);
    padlen = ps - q - 12 - 12;
    padat = po + q + 8;                                      /* where the padding data is in the image file system */
    put = (padat + 64 + 15) & ~15u;
    for (k = 0; k < NW; k++) need += (wn[k] + 15) & ~15u;
    if (put + need + 64 > padat + padlen) { free(t); NO("the G sounds do not fit: %u bytes free, %u needed\n", padlen, need + 128); }
    for (k = 0; k < NW; k++) {
        cpy(t + (put - po), wav[k], wn[k]);
        noff[k] = put; nsz[k] = wn[k];
        put = (put + wn[k] + 15) & ~15u;
    }
    q += chunk(t + q, "prVt", 0, padlen);
    q += chunk(t + q, "IEND", 0, 0);
    if (q != ps || png_ok(t, ps, 0) != 2) { free(t); NO("the new picture is not right\n"); }
    cpy(ifs + po, t, ps);
    free(t);
    SAY("new picture: black %ux%u, deflate %u B, prVt %u B at 0x%x, G sounds 0x%x..0x%x\n", w, h, zl, padlen, padat, noff[0], put);
    return 0;
}

/* the emergency image: a start signature at a unit of the whole flash, not image 1, with right sums */
P2 static int emergency(const char *raw)
{
    int fd = open(raw, 0);
    u32 at, st, so, ones = 0, found = 0;
    u8 h[64], *b;
    if (fd < 0) NO("%s cannot be read\n", raw);
    for (at = 0; at < 0x20000000u && !found; at += UNIT) {
        if (read_at(fd, at, h, 64) != 0) break;
        if (le32(h) != SIG) continue;
        if (same(h, img, 64)) { ones++; continue; }
        st = le32(h + 32); so = le32(h + 36);
        if (st < 64 || st >= so || so > MAXHEAD || (st & 3) || (so & 3)) continue;
        if (!(b = malloc(so))) break;
        if (read_at(fd, at, b, so) == 0 && sum32(b, st) == 0 && sum32(b + st, so - st) == 0) { found = 1; SAY("emergency image at 0x%x of the flash, %u bytes\n", at, so); }
        free(b);
    }
    close(fd);
    if (!ones) NO("image 1 is not in %s\n", raw);
    if (!found) NO("no emergency image found in %s\n", raw);
    return 0;
}

/* a stored image b (head bytes) against the image file system it must give (block 0 from b0): 0 = right */
P3 static int check(const u8 *b, const u8 *b0, const char *what)
{
    u32 n, dec, end, k, at;
    if (le32(b) != SIG || !same(b, img, startup)) NO("%s: start code\n", what);
    if (sum32(b, startup) != 0 || sum32(b + startup, stored - startup) != 0) NO("%s: check sum\n", what);
    if (blocks(b, startup, &n, &dec, &end) != 0 || n != nb || dec != isz || end > stored - 4) NO("%s: blocks\n", what);
    for (k = 0; k < n; k++) {
        if (bdec[k] != (k ? bdec[k - 1] + bdl[k - 1] : 0)) NO("%s: block %u\n", what, k);
        if (unlzo(b + bat[k] + 2, blen[k], scr, SCR) != (int)bdl[k]) NO("%s: block %u\n", what, k);
        if (!same(scr, (k == 0 ? b0 : ifs + bdec[k]), bdl[k])) NO("%s: block %u differs\n", what, k);
    }
    for (k = end; k < stored - 4; k++) if (b[k]) NO("%s: tail\n", what);
    for (k = stored; k < head; k++) if (b[k] != img[k]) NO("%s: after the image\n", what);
    for (at = 0x1000; at < head; at += 0x1000) if (le32(b + at) == SIG) NO("%s: a start signature at 0x%x\n", what, at);
    return 0;
}

/* the stored image: start code, block 0 (z0, n0), the other blocks as they were or compressed again, end, check sum */
P3 static int assemble(u8 *o, const u8 *z0, u32 n0)
{
    u32 p = startup, k, n;
    cpy(o, img, head);
    fill(o + startup, 0, stored - startup);
    for (k = 0; k < nb; k++) {
        n = k == 0 ? n0 : zk[k] ? zkl[k] : blen[k];
        if (p + 2 + n + 2 + 4 > stored) NO("does not fit at block %u\n", k);
        o[p] = (u8)(n >> 8); o[p + 1] = (u8)n;
        cpy(o + p + 2, k == 0 ? z0 : zk[k] ? zk[k] : img + bat[k] + 2, n);
        p += 2 + n;
    }
    o[p] = 0; o[p + 1] = 0; p += 2;
    put32(o + stored - 4, 0);
    put32(o + stored - 4, 0u - sum32(o + startup, stored - startup));
    SAY("stream end 0x%x, %u bytes free\n", p, stored - 4 - p);
    return 0;
}

P3 static int run(char **argv)
{
    int fd, r;
    u32 n, k, i, dec, d, po, ps, wo, ws, wd, no_, nsz_, sh_n, a0, b0, at0, maxl, cap, delta, comp, j, len0 = 0, sum_g;
    u8 *sh, ff[4], txt[16], h64[64];
    const char *pic;

    /* 1. image 1 as it is */
    fill(ff, 0xff, 4);
    if ((fd = open(argv[1], 0)) < 0) NO("%s cannot be read\n", argv[1]);
    if (read_at(fd, 0, h64, 64) != 0) { close(fd); NO("%s cannot be read\n", argv[1]); }
    startup = le32(h64 + 32); stored = le32(h64 + 36);
    if (le32(h64) != SIG) { close(fd); NO("image 1 has no start signature\n"); }
    if (startup < 64 || startup >= stored || (startup & 3) || (stored & 3) || stored + 4 > MAXHEAD) { close(fd); NO("header: start code %u, stored %u\n", startup, stored); }
    head = (stored + UNIT - 1) & ~(UNIT - 1);
    if (head < 2 * UNIT) { close(fd); NO("image 1 is too small\n"); }
    if (!(img = malloc(head))) { close(fd); NO("no memory\n"); }
    r = read_at(fd, 0, img, head);
    close(fd);
    if (r != 0) NO("%s cannot be read\n", argv[1]);
    for (k = stored; k < head; k++) if (img[k] != 0xff) NO("the flash after image 1 is not empty (0x%x)\n", k);
    if (sum32(img, startup) != 0 || sum32(img + startup, stored - startup) != 0) NO("image 1: check sum\n");
    for (k = 0x1000; k < head; k += 0x1000) if (le32(img + k) == SIG) NO("image 1: a start signature at 0x%x\n", k);
    SAY("image 1: start code %u B, stored %u B, written %u B\n", startup, stored, head);

    /* 2. its image file system */
    if (!(scr = malloc(SCR))) NO("no memory\n");
    if (blocks(img, startup, &nb, &dec, &send_) != 0) NO("image 1: the blocks do not unpack\n");
    if (nb < 2) NO("image 1: %u blocks\n", nb);
    if (!(ifs = malloc(dec + 4))) NO("no memory\n");
    for (k = 0; k < nb; k++) if (unlzo(img + bat[k] + 2, blen[k], ifs + bdec[k], bdl[k]) != (int)bdl[k]) NO("block %u\n", k);
    isz = dec;
    if (!same(ifs, (const u8 *)"imagefs", 7) || le32(ifs + 8) != isz || (isz & 3)) NO("image file system: header\n");
    if (sum32(ifs, isz) != 0) NO("image file system: check sum\n");
    SAY("image file system: %u B in %u blocks, block 0 %u B, stream end 0x%x\n", isz, nb, bdl[0], send_);

    /* 3. the pictures: the one shown, and the other one */
    if (file_of(wide, &d, &wo, &ws) != 0 || file_of(narrow, &d, &no_, &nsz_) != 0) NO("no %s and %s\n", wide, narrow);
    if (!(sh = load(argv[3], 0x400000, &sh_n))) NO("%s cannot be read\n", argv[3]);
    i = sh_n == ws && same(sh, ifs + wo, ws);
    k = sh_n == nsz_ && same(sh, ifs + no_, nsz_);
    free(sh);
    if (i == k) NO("%s is %s\n", argv[3], i ? "both pictures" : "neither picture of image 1");
    pic = i ? narrow : wide;
    po = i ? no_ : wo; ps = i ? nsz_ : ws;
    SAY("shown: %s; never shown: %s, %u B at 0x%x\n", i ? wide : narrow, pic, ps, po);
    r = png_ok(ifs + po, ps, 1);
    if (r == 2) NO("%s has a prVt chunk already (the G sounds, or another tool)\n", pic);
    if (r == 3) SAY("%s: a changed picture, a whole PNG and then zeros\n", pic);
    else if (r != 0) NO("%s is not a PNG as expected\n", pic);
    if (po < le32(ifs + 12) || po + ps > isz - 4) NO("picture position\n");

    /* 4. the PDC sounds: the 8 originals in the image, the 8 G ones */
    for (k = 0; k < NW; k++) {
        snprintf(path, sizeof path, "usr/share/wave/%s", names[k]);
        if (file_of(path, &wd, &wo, &ws) != 0) NO("no %s\n", path);
        if (ws < 44 || (wo < po + ps && wo + ws > po)) NO("%s position\n", path);
        if (wd + 32 > bdl[0]) NO("the entry of %s is not in block 0\n", path);
        wdir[k] = wd; woff[k] = wo; wsz[k] = ws;
        snprintf(path, sizeof path, "%s/%s", argv[4], names[k]);
        if (!(wav[k] = load(path, MAXWAV, &wn[k])) || wn[k] < 44) NO("%s cannot be read\n", path);
        for (i = 0; i < 44; i++) if ((i < 4 || i > 7) && i < 40 && wav[k][i] != ifs[wo + i]) NO("%s: header differs from the original at %u\n", names[k], i);
        if (le32(wav[k] + 4) != wn[k] - 8 || le32(wav[k] + 40) != wn[k] - 44) NO("%s: RIFF sizes\n", names[k]);
    }
    for (k = 0; k < NW; k++) for (i = 0; i < NW; i++) if (i != k && wdir[i] == wdir[k]) NO("entries\n");

    /* 5. the emergency image must be there (it starts when image 1 has no start signature) */
    if (emergency(argv[2]) != 0) return 1;

    /* 6. state O: the new picture, the check sum word of the image file system */
    if (new_picture(po, ps) != 0) return 1;
    put32(ifs + isz - 4, 0);
    put32(ifs + isz - 4, 0u - sum32(ifs, isz));

    /* 7. state G: the 8 entries in a copy of block 0; the time of PDCBeep.wav makes up for the sum */
    n = (bdl[0] + 3) & ~3u;
    if (n > isz || !(g0 = malloc(n))) NO("block 0\n");
    cpy(g0, ifs, n);
    delta = 0; a0 = 0xffffffffu; b0 = 0;
    for (k = 0; k < NW; k++) {
        delta += noff[k] - le32(ifs + wdir[k] + 24) + nsz[k] - le32(ifs + wdir[k] + 28);
        put32(g0 + wdir[k] + 24, noff[k]); put32(g0 + wdir[k] + 28, nsz[k]);
        if (wdir[k] + 20 < a0) a0 = wdir[k] + 20;
        if (wdir[k] + 32 > b0) b0 = wdir[k] + 32;
    }
    comp = le32(ifs + wdir[0] + 20) - delta;
    put32(g0 + wdir[0] + 20, comp);
    sum_g = sum32(ifs, isz) - sum32(ifs, n) + sum32(g0, n);
    if (sum32(ifs, isz) != 0 || sum_g != 0) NO("image file system sums\n");
    for (i = 0; i < n; i++) {
        if (g0[i] == ifs[i]) continue;
        for (k = 0; k < NW; k++) if (i >= wdir[k] + 20 && i < wdir[k] + 32) break;
        if (k == NW) NO("O and G differ outside the entries\n");
    }
    SAY("state G: time of PDCBeep.wav 0x%x (sum); entries 0x%x..0x%x\n", comp, a0, b0);

    /* 8. block 0 for both states: the literal range moved until every changed byte is at the same position mod 4 in the
          stored image as in the image file system: then the stored sums of O and G are the same */
    maxl = 0;
    for (k = 0; k < nb; k++) if (bdl[k] > maxl) maxl = bdl[k];
    cap = maxl + (maxl >> 3) + 1024;
    if (!(prev = malloc(maxl * 4 + 16)) || !(lpo = malloc((b0 - a0 + 64) * 4)) || !(lpg = malloc((b0 - a0 + 64) * 4)) || !(z0o = malloc(cap)) || !(z0g = malloc(cap))) NO("no memory\n");
    at0 = startup + 2;
    for (j = 0; j < 64; j++) {
        u32 a = a0 - j, ok = 1;
        int lo, lg;
        if (a > a0) break;
        for (i = 0; i < b0 - a; i++) lpo[i] = lpg[i] = -1;
        lo = enc(ifs, 0, bdl[0], a, b0, z0o, cap, lpo, prev);
        if (lo <= 0 || lo > 0xffff) NO("block 0 does not compress\n");
        for (k = 0; k < NW && ok; k++) for (i = wdir[k] + 20; i < wdir[k] + 32; i++) if (lpo[i - a] < 0 || ((at0 + (u32)lpo[i - a]) & 3) != (i & 3)) { ok = 0; break; }
        if (!ok) continue;
        lg = enc(g0, 0, bdl[0], a, b0, z0g, cap, lpg, prev);
        if (lg != lo) NO("block 0: lengths differ in the two states\n");
        for (i = 0; i < b0 - a; i++) if (lpo[i] != lpg[i]) NO("block 0: positions differ in the two states\n");
        for (i = 0, k = 0; i < (u32)lo; i++) if (z0o[i] != z0g[i]) k++;
        for (d = 0; d < b0 - a; d++) {
            if (g0[a + d] == ifs[a + d]) continue;
            if (lpo[d] < 0 || z0o[lpo[d]] != ifs[a + d] || z0g[lpo[d]] != g0[a + d]) NO("block 0: an entry byte is not a literal\n");
            k--;
        }
        if (k != 0) NO("block 0 differs outside the entries\n");
        len0 = (u32)lo;
        SAY("block 0: %u B (was %u), literals from 0x%x\n", len0, blen[0], a);
        break;
    }
    if (!len0) NO("no aligned block 0 found\n");
    if (at0 + len0 > UNIT) NO("block 0 is not in the first unit\n");

    /* 9. the blocks of the picture, compressed again */
    for (k = 1; k < nb; k++) {
        int z;
        if ((bdec[k] + bdl[k] <= po || bdec[k] >= po + ps) && k != nb - 1) continue; /* the last block: the check sum word */
        if (!(zk[k] = malloc(cap))) NO("no memory\n");
        z = enc(ifs, bdec[k], bdl[k], 0, 0, zk[k], cap, 0, prev);
        if (z <= 0 || z > 0xffff) NO("block %u does not compress\n", k);
        zkl[k] = (u32)z;
        if (unlzo(zk[k], zkl[k], scr, SCR) != (int)bdl[k] || !same(scr, ifs + bdec[k], bdl[k])) NO("block %u does not come back\n", k);
        SAY("block %u: %u B (was %u)\n", k, zkl[k], blen[k]);
    }

    /* 10. the two stored images, checked as the CIC reads them */
    if (!(outo = malloc(head)) || !(outg = malloc(head))) NO("no memory\n");
    if (assemble(outo, z0o, len0) != 0 || assemble(outg, z0g, len0) != 0) return 1;
    if (check(outo, ifs, "O") != 0 || check(outg, g0, "G") != 0) return 1;
    for (k = 0; k < head; k++) if (outo[k] != outg[k] && (k < 4 || k >= UNIT)) NO("O and G differ at 0x%x\n", k);
    if (!same(outo + stored - 4, outg + stored - 4, 4)) NO("check words\n");

    /* 11. the files */
    n = (u32)snprintf((char *)txt, sizeof txt, "%u\n", head);
    if (save(argv[5], "SIG4", img, 4) || save(argv[5], "FF4", ff, 4) || save(argv[5], "M0", img + 4, UNIT - 4) || save(argv[5], "MR", img + UNIT, head - UNIT)
        || save(argv[5], "O0", outo + 4, UNIT - 4) || save(argv[5], "G0", outg + 4, UNIT - 4) || save(argv[5], "GR", outo + UNIT, head - UNIT)
        || save(argv[5], "HEAD", txt, n)) NO("the files cannot be written in %s\n", argv[5]);
    SAY("READY: %s gets the G sounds, image of %u bytes\n", pic, head);
    return 0;
}

P2 int main(int argc, char **argv)
{
    SAY("chmpdc 1.1\n");
    if (argc != 6) { SAY("usage: chmpdc IMG RAW SHOWN WAVDIR OUTDIR\n"); return 2; }
    crc_init();
    return run(argv) ? 1 : 0;
}

extern char bss_end_sym[] __asm__("_bss_end");
__attribute__((used)) const void *const bss_end_marker = bss_end_sym;

/* program entry (as in the install menu and the start animation) */
__asm__(
"	.section .p0," P0FLAGS ",@progbits\n"
"	.global	__start\n"
"__start:\n"
"	mov.l	r0,@-r15\n"
"	mov.l	1f,r1\n"
"	mov.l	2f,r4\n"
"	jsr	@r1\n"
"	nop\n"
"	mov.l	@(4,r15),r4\n"
"	mov	r15,r5\n"
"	add	#8,r5\n"
"	mov	r4,r6\n"
"	shll2	r6\n"
"	add	#4,r6\n"
"	add	r5,r6\n"
"	mov	r4,r10\n"
"	mov	r5,r11\n"
"	mov	r6,r12\n"
"	mov	r6,r7\n"
"5:	mov.l	@r7,r1\n"
"	tst	r1,r1\n"
"	bf.s	5b\n"
"	add	#4,r7\n"
"	mov.l	3f,r0\n"
"	jsr	@r0\n"
"	nop\n"
"	mov	r10,r4\n"
"	mov	r11,r5\n"
"	mov.l	4f,r1\n"
"	jsr	@r1\n"
"	mov	r12,r6\n"
"	mov.l	6f,r1\n"
"	jmp	@r1\n"
"	mov	r0,r4\n"
"	.align	2\n"
"1:	.long	___set_fpscr\n"
"2:	.long	0xC0000\n"
"3:	.long	__init_libc\n"
"4:	.long	_main\n"
"6:	.long	_exit\n"
"	.text\n");
