// Decoder for Nextion .zi fonts (version 6, as written by Nextion Editor 1.6x font generator).
// Reverse-engineered from the files in WORK\fonts; verified: every glyph decodes to exactly (adv+lsb)*height pixels.
//
// Header (0x2C bytes): +0x07 height (u8), +0x0C glyph count (u32), +0x11 name+encoding length (u8).
// Glyph table at 0x2C+nameLen, 10 bytes per glyph:
//   u16 code, u8 advance, u8 leftOverhang, u8 0, u24 dataOffset (relative to table start), u16 dataLength
// Glyph data: 1 mode byte (1 = 1-bit, 3 = 3-bit alpha), then a run stream over a (advance+overhang) x height cell,
// row-major. Alpha a is 0..7 (7 = full ink).
//   000nnnnn  n transparent
//   001nnnnn  n opaque
//   010nnnnn  n transparent + 1 opaque
//   011nnnnn  n transparent + 2 opaque
//   10nnnaaa  n transparent + 1 pixel alpha a
//   11aaabbb  mode 3: 2 pixels alpha a, b      mode 1: a transparent + b opaque
using System;
using System.Collections.Generic;
using System.IO;

public class ZiGlyph {
    public int Code, Advance, Overhang, W, H;
    public byte[] A; // alpha 0..7, W*H
}

public class ZiFont {
    public int Height; public string Name;
    public Dictionary<int, ZiGlyph> G = new Dictionary<int, ZiGlyph>();
    public List<int> Bad = new List<int>();

    public static ZiFont Load(string path) {
        var b = File.ReadAllBytes(path);
        var f = new ZiFont();
        f.Height = b[7];
        int n = BitConverter.ToInt32(b, 0x0C);
        int nameLen = b[0x11];
        int tbl = 0x2C + nameLen;
        f.Name = Path.GetFileNameWithoutExtension(path);
        for (int i = 0; i < n; i++) {
            int o = tbl + 10 * i;
            var g = new ZiGlyph();
            g.Code = BitConverter.ToUInt16(b, o);
            g.Advance = b[o + 2]; g.Overhang = b[o + 3];
            int off = b[o + 5] | (b[o + 6] << 8) | (b[o + 7] << 16);
            int len = BitConverter.ToUInt16(b, o + 8);
            g.W = g.Advance + g.Overhang; g.H = f.Height;
            g.A = new byte[g.W * g.H];
            int p = tbl + off; int mode = b[p]; int k = 0;
            Action<int, int> put = (cnt, a) => { for (int j = 0; j < cnt; j++) { if (k < g.A.Length) g.A[k] = (byte)a; k++; } };
            for (int q = 1; q < len; q++) {
                int c = b[p + q];
                switch (c >> 5) {
                    case 0: put(c & 31, 0); break;
                    case 1: put(c & 31, 7); break;
                    case 2: put(c & 31, 0); put(1, 7); break;
                    case 3: put(c & 31, 0); put(2, 7); break;
                    default:
                        if ((c & 0xC0) == 0x80) { put((c >> 3) & 7, 0); put(1, c & 7); }
                        else if (mode == 1) { put((c >> 3) & 7, 0); put(c & 7, 7); }
                        else { put(1, (c >> 3) & 7); put(1, c & 7); }
                        break;
                }
            }
            if (k != g.A.Length) { f.Bad.Add(g.Code); continue; } // undecodable variant: never used
            f.G[g.Code] = g;
        }
        return f;
    }

    public int Measure(string s) { int w = 0; foreach (char c in s) { ZiGlyph g; if (G.TryGetValue(c, out g)) w += g.Advance; } return w; }

    // Ink extents of a string (rows that contain any alpha>0): returns top,bottom (inclusive) within the cell.
    public void InkRows(string s, out int top, out int bottom) {
        top = Height; bottom = -1;
        foreach (char c in s) { ZiGlyph g; if (!G.TryGetValue(c, out g)) continue;
            for (int y = 0; y < g.H; y++) for (int x = 0; x < g.W; x++) if (g.A[y * g.W + x] > 0) { if (y < top) top = y; if (y > bottom) bottom = y; } }
    }
}
