// Drawing surface in "ink level" space: every pixel is a level 0..1 of the single Audi red on black.
// Final colour = level * RED, quantised to RGB565, so the whole image is one hue ramp (no grey, no other hue).
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public class Canvas {
    public int W, H; public double[] L;
    // Primary red as the panel will show it: #E0001B -> RGB565 0xE003 -> (231,0,24) after 565 expansion.
    public const int R5 = 28, B5 = 3; // 0xE003 = r5 28, g6 0, b5 3

    public Canvas(int w, int h) { W = w; H = h; L = new double[w * h]; }

    public void Set(int x, int y, double v) { if (x < 0 || y < 0 || x >= W || y >= H) return; int i = y * W + x; if (v > L[i]) L[i] = v; }
    public void Put(int x, int y, double v) { if (x < 0 || y < 0 || x >= W || y >= H) return; L[y * W + x] = v; }
    public double Get(int x, int y) { if (x < 0 || y < 0 || x >= W || y >= H) return 0; return L[y * W + x]; }

    public void Fill(int x, int y, int w, int h, double v) { for (int j = y; j < y + h; j++) for (int i = x; i < x + w; i++) Put(i, j, v); }
    public void Clear(int x, int y, int w, int h) { Fill(x, y, w, h, 0); }

    // Text: xAlign 0 left, 1 centre, 2 right relative to x. y is the top of the font cell.
    // knockout: draw (1-alpha) over current level (for text cut out of a red field).
    public int Text(ZiFont f, string s, int x, int y, int xAlign, double level, bool knockout, int tracking) {
        int w = f.Measure(s) + tracking * Math.Max(0, s.Length - 1);
        int px = xAlign == 0 ? x : (xAlign == 1 ? x - w / 2 : x - w);
        foreach (char c in s) {
            ZiGlyph g; if (!f.G.TryGetValue(c, out g)) throw new Exception("glyph missing: '" + c + "' in " + f.Name);
            for (int yy = 0; yy < g.H; yy++) for (int xx = 0; xx < g.W; xx++) {
                int a = g.A[yy * g.W + xx]; if (a == 0) continue;
                int X = px - g.Overhang + xx, Y = y + yy;
                if (knockout) { double cur = Get(X, Y); Put(X, Y, Math.Min(cur, cur * (1 - a / 7.0))); }
                else Set(X, Y, level * a / 7.0);
            }
            px += g.Advance + tracking;
        }
        return w;
    }

    // Nextion Number component emulation: box painted bco (black), text right/centre/left aligned, vertically centred cell, clipped to box.
    public void NumberBox(ZiFont f, string s, int bx, int by, int bw, int bh, int xcen, int ycen) {
        Fill(bx, by, bw, bh, 0);
        int w = f.Measure(s);
        int x = xcen == 0 ? bx : (xcen == 1 ? bx + (bw - w) / 2 : bx + bw - w);
        int y = ycen == 0 ? by : (ycen == 1 ? by + (bh - f.Height) / 2 : by + bh - f.Height);
        int px = x;
        foreach (char c in s) {
            ZiGlyph g = f.G[c];
            for (int yy = 0; yy < g.H; yy++) for (int xx = 0; xx < g.W; xx++) {
                int a = g.A[yy * g.W + xx]; if (a == 0) continue;
                int X = px - g.Overhang + xx, Y = y + yy;
                if (X < bx || X >= bx + bw || Y < by || Y >= by + bh) continue;
                Set(X, Y, a / 7.0);
            }
            px += g.Advance;
        }
    }

    // Blit an alpha mask (levels 0..1) at x,y.
    public void Mask(double[] m, int mw, int mh, int x, int y, double level) {
        for (int j = 0; j < mh; j++) for (int i = 0; i < mw; i++) { double v = m[j * mw + i]; if (v > 0) Set(x + i, y + j, v * level); }
    }

    public static ushort To565(double v) {
        if (v <= 0) return 0; if (v > 1) v = 1;
        int r = (int)Math.Round(v * R5), b = (int)Math.Round(v * B5);
        return (ushort)((r << 11) | b);
    }
    public static Color Expand(ushort c) {
        int r = c >> 11, g = (c >> 5) & 63, b = c & 31;
        return Color.FromArgb((r << 3) | (r >> 2), (g << 2) | (g >> 4), (b << 3) | (b >> 2));
    }

    public Bitmap ToBitmap() {
        var bmp = new Bitmap(W, H, PixelFormat.Format24bppRgb);
        var d = bmp.LockBits(new Rectangle(0, 0, W, H), ImageLockMode.WriteOnly, PixelFormat.Format24bppRgb);
        var row = new byte[d.Stride];
        for (int y = 0; y < H; y++) {
            for (int x = 0; x < W; x++) { var c = Expand(To565(L[y * W + x])); row[3 * x] = c.B; row[3 * x + 1] = c.G; row[3 * x + 2] = c.R; }
            Marshal.Copy(row, 0, new IntPtr(d.Scan0.ToInt64() + (long)y * d.Stride), d.Stride);
        }
        bmp.UnlockBits(d);
        return bmp;
    }
    public void Save(string path) { using (var b = ToBitmap()) b.Save(path, ImageFormat.Png); }

    public Canvas Copy() { var c = new Canvas(W, H); Array.Copy(L, c.L, L.Length); return c; }
}
