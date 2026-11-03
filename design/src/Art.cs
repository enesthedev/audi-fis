// Reading the incumbent artwork (pics\orig, maroon 0x2800 ground with 0xD0C5 red art) as ink levels,
// cropping labels/icons and cleaning pixel-art icons into solid shapes.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Text;

public class Mask {
    public int W, H; public double[] V;
    public Mask(int w, int h) { W = w; H = h; V = new double[w * h]; }
    public double this[int x, int y] { get { return (x < 0 || y < 0 || x >= W || y >= H) ? 0 : V[y * W + x]; } set { if (x >= 0 && y >= 0 && x < W && y < H) V[y * W + x] = value; } }

    public static Mask FromOrig(string path) {
        using (var src = new Bitmap(path)) {
            var m = new Mask(src.Width, src.Height);
            var d = src.LockBits(new Rectangle(0, 0, src.Width, src.Height), ImageLockMode.ReadOnly, PixelFormat.Format24bppRgb);
            var row = new byte[d.Stride];
            for (int y = 0; y < src.Height; y++) {
                Marshal.Copy(new IntPtr(d.Scan0.ToInt64() + (long)y * d.Stride), row, 0, d.Stride);
                for (int x = 0; x < src.Width; x++) {
                    int r = row[3 * x + 2];
                    double t = (r - 41.0) / (214.0 - 41.0);
                    m.V[y * m.W + x] = t < 0 ? 0 : (t > 1 ? 1 : t);
                }
            }
            src.UnlockBits(d);
            return m;
        }
    }

    public Mask Crop(int x, int y, int w, int h) {
        var m = new Mask(w, h);
        for (int j = 0; j < h; j++) for (int i = 0; i < w; i++) m.V[j * w + i] = this[x + i, y + j];
        return m;
    }

    // Tight bounding box of pixels above thr inside a search rect.
    public Rectangle BBox(int x, int y, int w, int h, double thr) {
        int x0 = int.MaxValue, y0 = int.MaxValue, x1 = -1, y1 = -1;
        for (int j = y; j < y + h; j++) for (int i = x; i < x + w; i++) if (this[i, j] > thr) { if (i < x0) x0 = i; if (j < y0) y0 = j; if (i > x1) x1 = i; if (j > y1) y1 = j; }
        if (x1 < 0) return Rectangle.Empty;
        return new Rectangle(x0, y0, x1 - x0 + 1, y1 - y0 + 1);
    }

    public Mask Trim(double thr) { var r = BBox(0, 0, W, H, thr); return Crop(r.X, r.Y, r.Width, r.Height); }

    // Binary threshold then morphological closing with a (2r+1) square: fills the 1px grid seams of the pixel-art icons.
    public Mask Solidify(double thr, int r) {
        var b = new Mask(W, H);
        for (int i = 0; i < V.Length; i++) b.V[i] = V[i] > thr ? 1 : 0;
        var dil = new Mask(W, H);
        for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) { double v = 0; for (int j = -r; j <= r && v == 0; j++) for (int i = -r; i <= r; i++) if (b[x + i, y + j] > 0) { v = 1; break; } dil[x, y] = v; }
        var ero = new Mask(W, H);
        for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) { double v = 1; for (int j = -r; j <= r && v == 1; j++) for (int i = -r; i <= r; i++) { int X = x + i, Y = y + j; if (X < 0 || Y < 0 || X >= W || Y >= H) continue; if (dil[X, Y] == 0) { v = 0; break; } } ero[x, y] = v; }
        return ero;
    }

    // Snap soft antialiasing: below lo -> 0, above hi -> 1, ramp in between (keeps vector edges smooth but kills haze).
    public Mask Levels(double lo, double hi) {
        var m = new Mask(W, H);
        for (int i = 0; i < V.Length; i++) { double t = (V[i] - lo) / (hi - lo); m.V[i] = t < 0 ? 0 : (t > 1 ? 1 : t); }
        return m;
    }

    public string Ascii(double thr) {
        var sb = new StringBuilder();
        for (int y = 0; y < H; y++) { for (int x = 0; x < W; x++) { double v = V[y * W + x]; sb.Append(v > 0.75 ? '#' : (v > thr ? '+' : '.')); } sb.Append('\n'); }
        return sb.ToString();
    }
}
