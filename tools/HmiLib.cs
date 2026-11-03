using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

public class HmiEntry {
    public int Index; public string Name; public long Start; public long Size; public bool Deleted;
}

public class PicInfo {
    public int Id; public string EntryName; public HmiEntry Entry; public int Width; public int Height; public uint DataSize;
}

public static class Hmi {
    public static List<HmiEntry> ReadTable(byte[] b) {
        var list = new List<HmiEntry>();
        uint n = BitConverter.ToUInt32(b, 0);
        for (int i = 0; i < n; i++) {
            int o = 4 + 28 * i;
            int len = 0; while (len < 16 && b[o + len] != 0) len++;
            var e = new HmiEntry();
            e.Index = i;
            e.Name = Encoding.ASCII.GetString(b, o, len);
            e.Start = BitConverter.ToUInt32(b, o + 16);
            e.Size = BitConverter.ToUInt32(b, o + 20);
            e.Deleted = b[o + 24] != 0 || b[o] == 0;
            list.Add(e);
        }
        return list;
    }

    public static HmiEntry FindLive(List<HmiEntry> t, string name) {
        HmiEntry found = null;
        foreach (var e in t) {
            if (e.Deleted || e.Name != name) continue;
            if (found != null) throw new Exception("Ambiguous: more than one live entry named " + name);
            found = e;
        }
        return found;
    }

    // main.HMI: u32 resource count at +0x1C; 16-byte records (8-byte type, 8-byte name) start at +0x60.
    public static List<string> ReadResources(byte[] b, HmiEntry main) {
        var res = new List<string>();
        long m = main.Start;
        uint c = BitConverter.ToUInt32(b, (int)(m + 0x1C));
        for (int i = 0; i < c; i++) {
            int o = (int)(m + 0x60 + 16 * i);
            int len = 0; while (len < 8 && b[o + 8 + len] != 0) len++;
            res.Add(Encoding.ASCII.GetString(b, o + 8, len));
        }
        return res;
    }

    public static List<PicInfo> PicMap(byte[] b) {
        var t = ReadTable(b);
        var main = FindLive(t, "main.HMI");
        if (main == null) throw new Exception("no live main.HMI");
        var res = ReadResources(b, main);
        var pics = new List<PicInfo>();
        int id = 0;
        foreach (var r in res) {
            if (!r.EndsWith(".i")) continue;
            var p = new PicInfo(); p.Id = id++; p.EntryName = r; p.Entry = FindLive(t, r);
            if (p.Entry == null) throw new Exception("resource " + r + " has no live entry");
            ReadHeader(b, p);
            pics.Add(p);
        }
        return pics;
    }

    public static void ReadHeader(byte[] b, PicInfo p) {
        int s = (int)p.Entry.Start;
        if (b[s] != 0x0A || b[s + 1] != 0x64 || b[s + 2] != 0x01 || b[s + 3] != 0x00) throw new Exception("bad .i magic in " + p.EntryName);
        if (BitConverter.ToUInt32(b, s + 8) != 0x18) throw new Exception("unexpected .i header length in " + p.EntryName);
        p.Width = BitConverter.ToUInt16(b, s + 12);
        p.Height = BitConverter.ToUInt16(b, s + 14);
        p.DataSize = BitConverter.ToUInt32(b, s + 16);
        if (p.DataSize != (uint)(p.Width * p.Height * 2)) throw new Exception("datasize != w*h*2 in " + p.EntryName);
        if (24 + p.DataSize > p.Entry.Size) throw new Exception("pixel data exceeds entry in " + p.EntryName);
    }

    public static ushort[] ReadPixels(byte[] b, PicInfo p) {
        int n = p.Width * p.Height; var px = new ushort[n]; int s = (int)p.Entry.Start + 24;
        for (int i = 0; i < n; i++) px[i] = BitConverter.ToUInt16(b, s + 2 * i);
        return px;
    }

    // ---- colour helpers ----
    public static int R8(ushort c) { int r = c >> 11; return (r << 3) | (r >> 2); }
    public static int G8(ushort c) { int g = (c >> 5) & 63; return (g << 2) | (g >> 4); }
    public static int B8(ushort c) { int x = c & 31; return (x << 3) | (x >> 2); }
    public static ushort To565(int r, int g, int bl) {
        int r5 = (int)Math.Round(r * 31.0 / 255.0), g6 = (int)Math.Round(g * 63.0 / 255.0), b5 = (int)Math.Round(bl * 31.0 / 255.0);
        return (ushort)((r5 << 11) | (g6 << 5) | b5);
    }

    public static void SavePng(ushort[] px, int w, int h, string path) {
        using (var bmp = new Bitmap(w, h, PixelFormat.Format24bppRgb)) {
            var d = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format24bppRgb);
            var row = new byte[d.Stride];
            for (int y = 0; y < h; y++) {
                for (int x = 0; x < w; x++) {
                    ushort c = px[y * w + x];
                    row[3 * x] = (byte)B8(c); row[3 * x + 1] = (byte)G8(c); row[3 * x + 2] = (byte)R8(c);
                }
                Marshal.Copy(row, 0, new IntPtr(d.Scan0.ToInt64() + (long)y * d.Stride), d.Stride);
            }
            bmp.UnlockBits(d);
            bmp.Save(path, ImageFormat.Png);
        }
    }

    public static ushort[] LoadPng565(string path, out int w, out int h) {
        using (var src = new Bitmap(path)) {
            w = src.Width; h = src.Height;
            using (var bmp = new Bitmap(w, h, PixelFormat.Format24bppRgb)) {
                using (var g = Graphics.FromImage(bmp)) { g.DrawImageUnscaled(src, 0, 0); }
                var d = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format24bppRgb);
                var row = new byte[d.Stride]; var px = new ushort[w * h];
                for (int y = 0; y < h; y++) {
                    Marshal.Copy(new IntPtr(d.Scan0.ToInt64() + (long)y * d.Stride), row, 0, d.Stride);
                    for (int x = 0; x < w; x++) px[y * w + x] = To565(row[3 * x + 2], row[3 * x + 1], row[3 * x]);
                }
                bmp.UnlockBits(d);
                return px;
            }
        }
    }

    // ---- recolour ----
    // Source palette: bg 0x2800 (41,0,0) -> t=0, graphic 0xD0C5 (214,24,41) -> t=1.
    // t from red channel; luminance-robust: if G/B carry more signal than the red-family ramp
    // predicts (G ~ 24*t, B ~ 41*t), use the brightness implied by max(R, luma) so detail isn't lost.
    // Output in 565 space: t * (28, 0, 3)  == t * (224,0,27) truncated to 565; t=1 -> 0xE003 exactly.
    public const double R0 = 41, R1 = 214;
    public static double T(ushort c) {
        int r = R8(c), g = G8(c), b = B8(c);
        double tr = (r - R0) / (R1 - R0);
        // luminance-robust: green/blue far above the red ramp means non-red detail (grey/white/other hue)
        double ramp = Math.Max(0, Math.Min(1, tr));
        double expG = 24 * ramp, expB = 41 * ramp;
        double v = r;
        if (g > expG + 16 || b > expB + 16) {
            double luma = 0.299 * r + 0.587 * g + 0.114 * b;
            v = Math.Max(r, luma);
        }
        double t = (v - R0) / (R1 - R0);
        return t < 0 ? 0 : (t > 1 ? 1 : t);
    }
    public static ushort Recolor(ushort c) {
        double t = T(c);
        int r5 = (int)Math.Round(t * 28.0), b5 = (int)Math.Round(t * 27.0 / 8.0);
        return (ushort)((r5 << 11) | b5);
    }
    public static ushort[] RecolorAll(ushort[] px) {
        var o = new ushort[px.Length];
        for (int i = 0; i < px.Length; i++) o[i] = Recolor(px[i]);
        return o;
    }
    public static bool IsRedFamily(ushort c) {
        int r = R8(c), g = G8(c), b = B8(c);
        double tr = Math.Max(0, Math.Min(1, (r - R0) / (R1 - R0)));
        return !(g > 24 * tr + 16 || b > 41 * tr + 16);
    }

    public static string Stats(ushort[] px, int top) {
        var h = new Dictionary<ushort, int>();
        foreach (var c in px) { int v; h.TryGetValue(c, out v); h[c] = v + 1; }
        var l = new List<KeyValuePair<ushort, int>>(h); l.Sort((a, x) => x.Value.CompareTo(a.Value));
        var sb = new StringBuilder();
        int nonRed = 0; foreach (var kv in l) if (!IsRedFamily(kv.Key)) nonRed += kv.Value;
        sb.AppendFormat("distinct={0} nonRedFamilyPx={1} top:", h.Count, nonRed);
        for (int i = 0; i < Math.Min(top, l.Count); i++) {
            var c = l[i].Key;
            sb.AppendFormat(" 0x{0:X4}({1},{2},{3})x{4}", c, R8(c), G8(c), B8(c), l[i].Value);
        }
        return sb.ToString();
    }

    public static Dictionary<ushort, int> Hist(ushort[] px) {
        var h = new Dictionary<ushort, int>();
        foreach (var c in px) { int v; h.TryGetValue(c, out v); h[c] = v + 1; }
        return h;
    }
}
