/* splash: the install / uninstall screen of the volume popup (dxdragos1), drawn on a free layer of the CIC screen.
   Our own program, made for this project (it replaces the borrowed progress screen used before).
   It reads a progress file every 100 ms:  "<percent> <text>"   |   "ERR <text>"   |   "EXIT"
   and shows: VOLUME POPUP / INSTALLING... (or REMOVING..., FAILED in red) / a bar / the text / "by dxdragos1".
   The file gone after something was shown, EXIT, 20 s after 100 % or an error, or 240 s in all: it fades out and ends.
   usage: splash i|u|r PROGRESSFILE LOGFILE [TITLE]   (i install, u uninstall, r restore; TITLE default INSTALLER)
   Built like volume (build_splash.ps1): GCC 14 for SH4 on Compiler Explorer, linked onto the base volume
   binary's own PLT (only its libc/libgf imports are used); the font and panel colours are in font.bin. */
typedef struct FILE FILE;
extern FILE *fopen(const char *, const char *);
extern int fprintf(FILE *, const char *, ...);
extern int fflush(FILE *);
extern int fclose(FILE *);
extern char *fgets(char *, int, FILE *);
extern void *memset(void *, int, unsigned long);
extern long time(long *);
extern int usleep(unsigned);
extern void (*signal(int, void (*)(int)))(int);

extern int gf_dev_attach(void **, const char *, void *);
extern void gf_dev_detach(void *);
extern int gf_display_attach(void **, void *, unsigned, void *);
extern void gf_display_detach(void *);
extern int gf_display_get_layer_order(void *, unsigned, unsigned *);
extern int gf_display_set_layer_order(void *, unsigned *, unsigned);
extern int gf_layer_attach(void **, void *, unsigned, unsigned);
extern void gf_layer_detach(void *);
extern int gf_layer_query_state(void *, void *);
extern void gf_layer_enable(void *);
extern void gf_layer_disable(void *);
extern void gf_layer_set_surfaces(void *, void **, int);
extern void gf_layer_set_src_viewport(void *, int, int, int, int);
extern void gf_layer_set_dst_viewport(void *, int, int, int, int);
extern void gf_layer_set_blending(void *, const void *);
extern void gf_layer_set_chroma(void *, const void *);
extern int gf_layer_update(void *, unsigned);
extern int gf_surface_create_layer(void **, void **, int, int, int, int, unsigned, void *, unsigned);
extern void gf_surface_free(void *);
extern int gf_context_create(void **);
extern void gf_context_free(void *);
extern int gf_context_set_surface(void *, void *);
extern void gf_context_set_fgcolor(void *, unsigned);
extern int gf_draw_begin(void *);
extern void gf_draw_end(void *);
extern int gf_draw_flush(void *);
extern void gf_draw_rect(void *, int, int, int, int);

#include "font.h"

#ifndef VIEW
#define VIEW 1
#endif
#ifndef __sh__ /* the tests on a PC */
#undef VIEW
#define VIEW 0
#define P1
#define P2
#define P3
#else
#if VIEW == 4
#define P3 __attribute__((section(".p3,\"ax\",@progbits !")))
#else
#define P3 __attribute__((section(".p3,\"a\",@progbits !")))
#endif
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
#if VIEW == 3
#define ZZFLAGS "\"ax\""
#else
#define ZZFLAGS "\"a\""
#endif
__asm__("	.section .zz," ZZFLAGS ",@progbits\n	.short 0x0009\n	.text\n");
#endif

#define MAXL 8
#define CAPTURE 6 /* camera, video and CarPlay: never touched */
#define FMT 0x1420 /* BGRA8888, as the popup */
#define GLOBAL_ALPHA 0x40000u
#define ALPHA_MAX 245

/* colours (the popup's) */
#define C_FRAME_TOP 0xb4b9be
#define C_FRAME_SIDE 0x5a5f65
#define C_FRAME_BOT 0x222427
#define C_INK 0xf2f3f4
#define C_DIM 0xa9adb1
#define C_ERR 0xe0463c
#define C_WELL_TOP 0x000000
#define C_WELL_BOT 0x17191b
#define C_FILL_TOP 0xf9f9f6
#define C_FILL_BOT 0xbfc0bb
#define C_ERR_TOP 0xf05a50
#define C_ERR_BOT 0xa8302a
#define C_LINE 0x2c3035

/* layout inside the panel */
#define TITLE_Y 30
#define STATUS_Y 92
#define BAR_X 70
#define BAR_Y 150
#define BAR_W (BW - 2 * BAR_X)
#define BAR_H 14
#define MSG_Y 186
#define LINE_Y 246
#define BY_Y 258

static FILE *lg;
static int loglines;
#define LOG(...) do { if (lg && loglines < 300) { ++loglines; fprintf(lg, __VA_ARGS__); fflush(lg); } } while (0)

static volatile int stopping;
P1 static void on_signal(int s) { (void)s; stopping = 1; }
P1 static unsigned le32(const unsigned char *p) { return (unsigned)p[0] | (unsigned)p[1] << 8 | (unsigned)p[2] << 16 | (unsigned)p[3] << 24; }
P1 static void put32(unsigned char *p, unsigned v) { p[0] = v; p[1] = v >> 8; p[2] = v >> 16; p[3] = v >> 24; }

P1 static unsigned udiv(unsigned a, unsigned b) /* no division in the CPU */
{
    unsigned q = 0, bit = 1;
    if (!b) return 0;
    while (b < a && !(b & 0x80000000u)) { b <<= 1; bit <<= 1; }
    while (bit) { if (a >= b) { a -= b; q |= bit; } b >>= 1; bit >>= 1; }
    return q;
}

P1 static unsigned mix(unsigned from, unsigned to, int k, int n)
{
    unsigned c = 0;
    int s;
    if (k <= 0) return from;
    if (k >= n) return to;
    for (s = 0; s < 24; s += 8) {
        int a = from >> s & 0xff, b = to >> s & 0xff;
        unsigned d = udiv((unsigned)(b > a ? b - a : a - b) * (unsigned)k, (unsigned)n);
        c |= (unsigned)(b > a ? a + (int)d : a - (int)d) << s;
    }
    return c;
}

/* ---------- drawing on our picture ---------- */

static int W, H;
static void *own, *surf, *ctx;

P1 static void color(unsigned c) { gf_context_set_fgcolor(ctx, 0xff000000u | c); }

P1 static void box(int x, int y, int w, int h)
{
    if (x < 0) { w += x; x = 0; }
    if (x + w > BW) w = BW - x;
    if (y < 0 || w <= 0 || h <= 0 || y + h > BH) return;
    gf_draw_rect(ctx, x, y, x + w - 1, y + h - 1);
}

P1 static int glyph_w(int big, int ch)
{
    const unsigned *inf = big ? f0_info : f1_info;
    if (ch < 32 || ch > 126) ch = '?';
    return (int)(inf[ch - 32] >> 16 & 0xff);
}

P1 static int text_w(int big, const char *s)
{
    int w = 0;
    for (; *s; ++s) w += glyph_w(big, (unsigned char)*s);
    return w;
}

P1 static void glyph(int big, int x0, int y0, int ch, unsigned ink)
{
    const unsigned *inf = big ? f0_info : f1_info, *run = big ? f0_run : f1_run;
    int gh = big ? F0_H : F1_H, gw, i, end, x = 0, y = 0;
    if (ch < 32 || ch > 126) ch = '?';
    gw = (int)(inf[ch - 32] >> 24);
    end = (int)(inf[ch - 32 + 1] & 0xffff);
    if (ch == 126) end = (int)inf[95];
    for (i = (int)(inf[ch - 32] & 0xffff); i < end && y < gh; ++i) {
        int n = (int)(run[i] >> 4), a = (int)(run[i] & 15);
        if (a) { color(mix(pan_c[y0 + y < BH ? y0 + y : BH - 1], ink, a, 15)); box(x0 - 1 + x, y0 + y, n, 1); }
        x += n;
        if (x >= gw) { x = 0; ++y; }
    }
}

P1 static void text(int big, int y, const char *s, unsigned ink) /* centred */
{
    int x = (BW - text_w(big, s)) / 2;
    for (; *s; ++s) { glyph(big, x, y, (unsigned char)*s, ink); x += glyph_w(big, (unsigned char)*s); }
}

static int pct, err, mode_u;
static char msg[64];
static const char *title = "INSTALLER";

P1 static void paint(void)
{
    int y, fill;
    const char *st;
    if (gf_context_set_surface(ctx, surf) != 0 || gf_draw_begin(ctx) != 0) return;
    for (y = 0; y < BH; ++y) { color(pan_c[y]); box(0, y, BW, 1); }
    color(C_FRAME_TOP); box(0, 0, BW, 1);
    color(C_FRAME_BOT); box(0, BH - 1, BW, 1);
    color(C_FRAME_SIDE); box(0, 1, 1, BH - 2); box(BW - 1, 1, 1, BH - 2);
    text(1, TITLE_Y, title, C_INK);
    st = err ? "FAILED" : mode_u == 1 ? (pct >= 100 ? "REMOVED" : "REMOVING...") : mode_u == 2 ? (pct >= 100 ? "RESTORED" : "RESTORING...")
        : (pct >= 100 ? "INSTALLED" : "INSTALLING...");
    text(0, STATUS_Y, st, err ? C_ERR : C_DIM);
    fill = err ? BAR_W : (int)udiv((unsigned)(BAR_W * (pct < 0 ? 0 : pct > 100 ? 100 : pct)), 100);
    for (y = 0; y < BAR_H; ++y) {
        if (fill > 0) { color(err ? mix(C_ERR_TOP, C_ERR_BOT, y, BAR_H - 1) : mix(C_FILL_TOP, C_FILL_BOT, y, BAR_H - 1)); box(BAR_X, BAR_Y + y, fill, 1); }
        if (fill < BAR_W) { color(mix(C_WELL_TOP, C_WELL_BOT, y, BAR_H - 1)); box(BAR_X + fill, BAR_Y + y, BAR_W - fill, 1); }
    }
    text(0, MSG_Y, msg, C_INK);
    color(C_LINE); box(BAR_X, LINE_Y, BAR_W, 1);
    text(0, BY_Y, "by dxdragos1", C_DIM);
    gf_draw_flush(ctx); gf_draw_end(ctx);
}

/* ---------- the progress file ---------- */

P1 static int read_progress(const char *file) /* 1: changed, 0: same, -1: missing, -2: EXIT */
{
    char line[96], *p;
    int i, v = 0, e = 0, changed;
    FILE *f = fopen(file, "r");
    if (!f) return -1;
    p = fgets(line, sizeof line, f);
    fclose(f);
    if (!p) return 0; /* being written */
    if (line[0] == 'E' && line[1] == 'X' && line[2] == 'I' && line[3] == 'T') return -2;
    if (line[0] == 'E' && line[1] == 'R' && line[2] == 'R') { e = 1; p = line + 3; }
    else { for (p = line; *p >= '0' && *p <= '9'; ++p) v = v * 10 + (*p - '0'); if (p == line) return 0; }
    while (*p == ' ') ++p;
    changed = e != err || (!e && v != pct);
    for (i = 0; p[i] && p[i] != '\n' && p[i] != '\r' && i < (int)sizeof msg - 1; ++i) {
        char c = p[i] >= 'a' && p[i] <= 'z' ? p[i] - 32 : p[i];
        if (msg[i] != c) changed = 1;
        msg[i] = c;
    }
    if (msg[i]) changed = 1;
    msg[i] = 0;
    while (i > 0 && text_w(0, msg) > BW - 40) msg[--i] = 0; /* what does not fit is cut */
    err = e; if (!e) pct = v;
    return changed;
}

/* ---------- our layer ---------- */

#define X0 ((W - BW) / 2)
#define Y0 ((H - BH) / 2)
static void *peekl[MAXL];
static int nl, mine = -1, home = -1, alpha, fade = 1, fade_known, was_src[4], was_dst[4];
static const unsigned solid[4];

P2 static int layer_on(int n, int *src, int *dst)
{
    unsigned char b[512] __attribute__((aligned(8)));
    int i;
    memset(b, 0, sizeof b);
    if (gf_layer_query_state(peekl[n], b) != 0) return -1;
    for (i = 0; i < 4; ++i) { src[i] = (int)le32(b + 16 + 4 * i); dst[i] = (int)le32(b + 32 + 4 * i); }
    return le32(b) != 0;
}

P2 static void blending(void)
{
    unsigned char a[40] __attribute__((aligned(8)));
    memset(a, 0, sizeof a);
    if (fade) { put32(a, GLOBAL_ALPHA); a[16] = a[17] = (unsigned char)alpha; } else a[16] = 0xff;
    gf_layer_set_blending(own, a);
}

P2 static int place(void)
{
    int rc;
    gf_layer_set_surfaces(own, &surf, 1);
    gf_layer_set_src_viewport(own, 0, 0, BW - 1, BH - 1);
    gf_layer_set_dst_viewport(own, X0, Y0, X0 + BW - 1, Y0 + BH - 1);
    blending();
    gf_layer_set_chroma(own, solid);
    gf_layer_enable(own);
    rc = gf_layer_update(own, 0);
    if (rc == 0) { fade_known = 1; return 0; }
    if (fade && !fade_known) { LOG("fade refused rc=%d, going on without\n", rc); fade = 0; return place(); }
    return rc;
}

P2 static int get_order(void *disp, unsigned *o)
{
    int i, seen = 0;
    if (gf_display_get_layer_order(disp, (unsigned)nl, o) != 0) return -1;
    for (i = 0; i < nl; ++i) { if (o[i] >= (unsigned)nl) return -1; seen |= 1 << o[i]; }
    return seen == (1 << nl) - 1 ? 0 : -1;
}

P2 static int move_to(void *disp, int n, int where)
{
    unsigned o[MAXL], w[MAXL + 1];
    int i, k = 0;
    if (get_order(disp, o) != 0) return -1;
    if (o[where] == (unsigned)n) return 0;
    for (i = 0; i < nl; ++i) if (o[i] == (unsigned)n && home < 0) home = i;
    for (i = 0; i < nl; ++i) {
        if (k == where) w[k++] = (unsigned)n;
        if (o[i] != (unsigned)n) w[k++] = o[i];
    }
    if (k == where) w[k++] = (unsigned)n;
    if (k != nl) return -1;
    return gf_display_set_layer_order(disp, w, 0) == 0 ? 1 : -1;
}

P2 static void drop(void)
{
    if (ctx) gf_context_free(ctx);
    if (surf) gf_surface_free(surf);
    if (own) gf_layer_detach(own);
    ctx = surf = own = 0;
    mine = -1;
}

P2 static int claim(void *disp)
{
    static const int pick[] = {7, 5, 4, 3, 1};
    unsigned i;
    int rc, src[4], dst[4], k;
    for (i = 0; i < sizeof pick / sizeof pick[0]; ++i) {
        int n = pick[i];
        if (n >= nl || n == CAPTURE || !peekl[n] || layer_on(n, src, dst) != 0) continue;
        if ((rc = gf_layer_attach(&own, disp, (unsigned)n, 1)) != 0) { own = 0; LOG("layer %d: attach rc=%d\n", n, rc); continue; }
        rc = gf_surface_create_layer(&surf, &own, 1, 0, BW, BH, FMT, 0, 1);
        if (rc != 0) { surf = 0; LOG("layer %d: picture rc=%d\n", n, rc); drop(); continue; }
        if (gf_context_create(&ctx) != 0) { ctx = 0; drop(); continue; }
        if (gf_context_set_surface(ctx, surf) != 0) { drop(); continue; }
        for (k = 0; k < 4; ++k) { was_src[k] = src[k]; was_dst[k] = dst[k]; }
        mine = n;
        paint();
        alpha = 0;
        if ((rc = place()) != 0) { LOG("layer %d: place rc=%d\n", n, rc); gf_layer_disable(own); gf_layer_update(own, 0); drop(); continue; }
        LOG("layer %d: %dx%d at %d,%d, to the front %d\n", n, BW, BH, X0, Y0, move_to(disp, n, nl - 1));
        return 0;
    }
    LOG("no free layer\n");
    return -1;
}

P2 static void take_down(void *disp)
{
    unsigned char a[40] __attribute__((aligned(8)));
    int rc, n = mine;
    gf_layer_disable(own);
    memset(a, 0, sizeof a); a[16] = 0xff; gf_layer_set_blending(own, a);
    gf_layer_set_chroma(own, solid);
    gf_layer_set_src_viewport(own, was_src[0], was_src[1], was_src[2], was_src[3]);
    gf_layer_set_dst_viewport(own, was_dst[0], was_dst[1], was_dst[2], was_dst[3]);
    rc = gf_layer_update(own, 0);
    LOG("layer %d: off rc=%d\n", n, rc);
    drop();
    if (home >= 0) LOG("layer %d: back in place %d\n", n, move_to(disp, n, home));
}

/* ---------- main ---------- */

#define TICK_MS 50
#define IN_STEP (ALPHA_MAX / 6 + 1)
#define OUT_STEP (ALPHA_MAX / 8 + 1)
#define HOLD_MS 20000
#define MAX_MS 240000

P2 int main(int argc, char **argv)
{
    void *dev = 0, *disp = 0;
    unsigned char dinfo[512] __attribute__((aligned(8))), sinfo[512] __attribute__((aligned(8)));
    int rc, i, src[4], dst[4], seen = 0, leaving = 0;
    long now = 0, done_at = -1, next_read = 0;

    if (argc < 4) return 2;
    mode_u = argv[1][0] == 'u' ? 1 : argv[1][0] == 'r' ? 2 : 0;
    if (argc > 4 && argv[4][0]) {
        static char t[32];
        for (i = 0; argv[4][i] && i < (int)sizeof t - 1; ++i) t[i] = argv[4][i] >= 'a' && argv[4][i] <= 'z' ? argv[4][i] - 32 : argv[4][i];
        t[i] = 0;
        while (i > 0 && text_w(1, t) > BW - 40) t[--i] = 0;
        title = t;
    }
    lg = fopen(argv[3], "w");
    signal(15, on_signal);
    signal(2, on_signal);
    signal(1, (void (*)(int))1);
    LOG("splash v2 2026-12-27 (dxdragos1) %s, %s\n", mode_u == 1 ? "uninstall" : mode_u == 2 ? "restore" : "install", title);
    msg[0] = 'P'; msg[1] = 'L'; msg[2] = 'E'; msg[3] = 'A'; msg[4] = 'S'; msg[5] = 'E'; msg[6] = ' ';
    msg[7] = 'W'; msg[8] = 'A'; msg[9] = 'I'; msg[10] = 'T'; msg[11] = 0;
    if (read_progress(argv[2]) >= 0) seen = 1;

    memset(dinfo, 0, sizeof dinfo);
    memset(sinfo, 0, sizeof sinfo);
    if ((rc = gf_dev_attach(&dev, 0, dinfo)) != 0) { dev = 0; LOG("gf_dev_attach rc=%d\n", rc); goto end; }
    if ((rc = gf_display_attach(&disp, dev, 0, sinfo)) != 0) { disp = 0; LOG("gf_display_attach rc=%d\n", rc); goto end; }
    W = sinfo[8] | sinfo[9] << 8;
    H = sinfo[10] | sinfo[11] << 8;
    LOG("display %dx%d\n", W, H);
    if (W < 800 || H < 320 || W > 2048 || H > 1024) { LOG("unexpected screen size\n"); goto end; }
    for (nl = 0; nl < MAXL && gf_layer_attach(&peekl[nl], disp, (unsigned)nl, 1) == 0; ++nl) ;
    if (claim(disp) != 0) goto out;

    while (!stopping) {
        if (now >= next_read && !leaving) {
            next_read = now + 100;
            rc = read_progress(argv[2]);
            if (rc == -2) { LOG("%ld ms EXIT\n", now); leaving = 1; }
            else if (rc == -1) { if (seen) { LOG("%ld ms progress file gone\n", now); leaving = 1; } }
            else {
                seen = 1;
                if (rc == 1) { LOG("%ld ms %s %d %s\n", now, err ? "ERR" : "at", pct, msg); paint(); place(); }
                if ((err || pct >= 100) && done_at < 0) done_at = now;
            }
            if (done_at >= 0 && now - done_at >= HOLD_MS) leaving = 1;
            if (now >= MAX_MS) { LOG("%ld ms time is up\n", now); leaving = 1; }
        }
        /* somebody else took our layer: give it back at once */
        if (layer_on(mine, src, dst) == 1 && (dst[0] != X0 || dst[1] != Y0)) { LOG("%ld ms layer taken by the iDrive\n", now); drop(); goto out; }
        if (!leaving && alpha < ALPHA_MAX) { alpha += IN_STEP; if (alpha > ALPHA_MAX) alpha = ALPHA_MAX; place(); }
        if (leaving) {
            if (!fade) break;
            alpha -= OUT_STEP;
            if (alpha <= 0) break;
            place();
        }
        if (!leaving && (now & 1023) < TICK_MS) move_to(disp, mine, nl - 1); /* stay in front */
        usleep(TICK_MS * 1000);
        now += TICK_MS;
    }
    alpha = 0;
    take_down(disp);
out:
    for (i = 0; i < nl; ++i) gf_layer_detach(peekl[i]);
end:
    if (disp) gf_display_detach(disp);
    if (dev) gf_dev_detach(dev);
    loglines = 0;
    LOG("done\n");
    if (lg) fclose(lg);
    return 0;
}

#ifdef __sh__
extern char bss_end_sym[] __asm__("_bss_end");
__attribute__((used)) const void *const bss_end_marker = bss_end_sym;

/* program entry: the same start code as the volume popup, calling the host binary's PLT */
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
#endif
