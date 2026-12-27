// Makes the install screen's data for splash.c: two sizes of BMW Type (Frutiger.ttf from the CIC) as glyph runs,
// and the panel's row colours. Output: font.bin (placed at 0x08050000 on the CIC), font.h, font.ld, font_data.c.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.IO;
using System.Text;

public static class FontGen
{
    public const int BW = 760, BH = 300;
    public const uint BASE = 0x08050000;
    static Color C(int rgb) { return Color.FromArgb(rgb >> 16 & 255, rgb >> 8 & 255, rgb & 255); }
    static int Lerp(int a, int b, int k, int n) { return a + (b - a) * k / n; }
    static int LerpC(int a, int b, int k, int n)
    {
        return Lerp(a >> 16 & 255, b >> 16 & 255, k, n) << 16 | Lerp(a >> 8 & 255, b >> 8 & 255, k, n) << 8 | Lerp(a & 255, b & 255, k, n);
    }

    // one size: cell height, baseline offset, per glyph (32..126) bitmap width, advance, first run; runs = len<<4 | alpha(0..15)
    class Face { public int h; public List<uint> info = new List<uint>(); public List<uint> runs = new List<uint>(); }

    static Face Make(FontFamily fam, float px)
    {
        var f = new Face();
        using (var font = new Font(fam, px, FontStyle.Regular, GraphicsUnit.Pixel))
        using (var tmp = new Bitmap(8, 8))
        using (var g0 = Graphics.FromImage(tmp))
        {
            var sf = StringFormat.GenericTypographic; sf.FormatFlags |= StringFormatFlags.MeasureTrailingSpaces;
            int asc = (int)Math.Ceiling(px * fam.GetCellAscent(FontStyle.Regular) / fam.GetEmHeight(FontStyle.Regular));
            int desc = (int)Math.Ceiling(px * fam.GetCellDescent(FontStyle.Regular) / fam.GetEmHeight(FontStyle.Regular));
            f.h = asc + desc;
            for (int ch = 32; ch < 127; ch++)
            {
                string s = ((char)ch).ToString();
                float adv = ch == 32 ? g0.MeasureString("a a", font, 1000, sf).Width - g0.MeasureString("aa", font, 1000, sf).Width
                                     : g0.MeasureString(s, font, 1000, sf).Width;
                int a = Math.Max(1, (int)Math.Round(adv)), w = a + 3;
                using (var b = new Bitmap(w, f.h))
                using (var g = Graphics.FromImage(b))
                {
                    g.Clear(Color.Black); g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
                    g.DrawString(s, font, Brushes.White, 1, 0, sf);
                    int start = f.runs.Count;
                    for (int y = 0; y < f.h; y++)
                        for (int x = 0; x < w; )
                        {
                            int v = (b.GetPixel(x, y).R * 15 + 127) / 255, n = 1;
                            while (x + n < w && n < 4095 && (b.GetPixel(x + n, y).R * 15 + 127) / 255 == v) n++;
                            f.runs.Add((uint)(n << 4 | v)); x += n;
                        }
                    if (w > 255 || a > 255 || start > 65535) throw new Exception("glyph too big");
                    f.info.Add((uint)(w << 24 | a << 16 | start));
                }
            }
            f.info.Add((uint)f.runs.Count); // end of the last glyph
        }
        return f;
    }

    public static string Run(string fontFile, string dir, float big, float small)
    {
        var pfc = new PrivateFontCollection(); pfc.AddFontFile(fontFile);
        var fam = pfc.Families[0];
        var faces = new[] { Make(fam, big), Make(fam, small) };
        // panel rows: the popup's shading (top 0x41474e -> bottom 0x14171a)
        var pan = new List<uint>();
        for (int y = 0; y < BH; y++) pan.Add((uint)LerpC(0x41474e, 0x14171a, y, BH - 1));
        var arrays = new List<KeyValuePair<string, List<uint>>> {
            new KeyValuePair<string, List<uint>>("pan_c", pan),
            new KeyValuePair<string, List<uint>>("f0_info", faces[0].info), new KeyValuePair<string, List<uint>>("f0_run", faces[0].runs),
            new KeyValuePair<string, List<uint>>("f1_info", faces[1].info), new KeyValuePair<string, List<uint>>("f1_run", faces[1].runs) };
        var h = new StringBuilder(); var ld = new StringBuilder(); var c = new StringBuilder();
        h.AppendFormat("/* made by FontGen.cs: BMW Type from the CIC, {0} px and {1} px; panel {2}x{3}; data in font.bin */\n", big, small, BW, BH);
        h.AppendFormat("#define BW {0}\n#define BH {1}\n#define F0_H {2}\n#define F1_H {3}\n", BW, BH, faces[0].h, faces[1].h);
        uint at = BASE;
        using (var bin = new BinaryWriter(File.Create(Path.Combine(dir, "font.bin"))))
            foreach (var kv in arrays)
            {
                h.AppendFormat("extern const unsigned {0}[{1}];\n", kv.Key, kv.Value.Count);
                ld.AppendFormat("_{0} = 0x{1:x};\n", kv.Key, at);
                c.AppendFormat("const unsigned {0}[{1}] = {{", kv.Key, kv.Value.Count);
                for (int i = 0; i < kv.Value.Count; i++) { bin.Write(kv.Value[i]); c.Append(i > 0 ? "," : "").Append(kv.Value[i]); }
                c.Append("};\n");
                at += (uint)(4 * kv.Value.Count);
            }
        h.AppendFormat("#define FONT_SIZE {0}\n", at - BASE);
        File.WriteAllText(Path.Combine(dir, "font.h"), h.ToString());
        File.WriteAllText(Path.Combine(dir, "font.ld"), ld.ToString());
        File.WriteAllText(Path.Combine(dir, "font_data.c"), c.ToString());
        return string.Format("{0}: heights {1}/{2}, runs {3}+{4}, font.bin {5} bytes", fam.Name, faces[0].h, faces[1].h, faces[0].runs.Count, faces[1].runs.Count, at - BASE);
    }
}
