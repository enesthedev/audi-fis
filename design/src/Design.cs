// Builds the redesigned Nextion backgrounds (pic 91..100) and the previews.
// All geometry tokens are documented in WORK\design\DESIGN.md; keep the two in sync.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;

public static class Design {
    // ---- colour tokens (ink levels of the one red; see Canvas.To565) ----
    public const double INK = 1.0;    // 0xE003 (231,0,24)  text, values, warning field
    public const double DIM = 0.33;   // 0x4801 (74,0,8)    rules, page icons, tap mark - never text

    // ---- grid ----
    public const int ML = 20, MR = 300;        // 20 px side margins
    public const int RULE = 2;                 // every rule is 2 px
    public const int HEADER_TOP = 14;          // font-0 cell top of "Audi Sport MMI"
    public const int HEADER_RULE = 44;         // y of header rule
    public const int UNIT_GAP = 5;             // value box right edge -> unit ink
    public const int CAP23 = 17, CAP35 = 26;   // baseline row inside the 23 / 35 px font cells

    static ZiFont F0, F1, F2;
    static Dictionary<string, Mask> Units = new Dictionary<string, Mask>();
    static Dictionary<string, int> UnitBase = new Dictionary<string, int>(); // baseline row inside unit mask
    static string WORK;

    public static void Init(string work) {
        WORK = work;
        F0 = ZiFont.Load(Path.Combine(work, @"fonts\Audi Type 23px ASCII Bold.zi"));
        F1 = ZiFont.Load(Path.Combine(work, @"fonts\Audi Type 35px ASCII Bold.zi"));
        F2 = ZiFont.Load(Path.Combine(work, @"fonts\Audi Type 80px ASCII Bold.zi"));
        // Unit lettering cropped from the incumbent overview (Audi Type, vector-antialiased).
        var o = Mask.FromOrig(Path.Combine(work, @"pics\orig\pic_91.png"));
        AddUnit(o, "kPa", 272, 90, 30, 18);
        AddUnit(o, "bar", 272, 139, 30, 18);
        AddUnit(o, "°C", 280, 188, 24, 18);
        AddUnit(o, "λ", 282, 285, 22, 20);
        AddUnit(o, "%", 280, 335, 24, 18);
    }

    static void AddUnit(Mask src, string name, int x, int y, int w, int h) {
        var m = src.Crop(x, y, w, h).Levels(0.08, 0.92).Trim(0.15);
        Units[name] = m;
        UnitBase[name] = m.H - 1; // none of the units has a descender (λ sits on the baseline)
    }

    // ---- primitives ----
    static void HRule(Canvas c, int y, int x0, int x1, double lvl) { c.Fill(x0, y, x1 - x0, RULE, lvl); }

    static void Header(Canvas c) {
        c.Text(F0, "Audi Sport MMI", ML, HEADER_TOP, 0, INK, false, 0);
        HRule(c, HEADER_RULE, ML, MR, DIM);
    }

    // Label in font 0 whose baseline sits on `baseline`.
    static void Label(Canvas c, string s, int baseline) { c.Text(F0, s, ML, baseline - CAP23, 0, INK, false, 0); }

    static void Unit(Canvas c, string u, int x, int baseline) {
        var m = Units[u]; c.Mask(m.V, m.W, m.H, x, baseline - UnitBase[u], INK);
    }

    // A font-1 value row: box (bx,by,bw,30). Value baseline = by + (30-35)/2 + 26.
    static int RowBaseline(int by) { return by + (30 - 35) / 2 + CAP35; }

    static void Row(Canvas c, string label, string unit, int bx, int by, int bw) {
        int bl = RowBaseline(by);
        Label(c, label, bl);
        if (unit != null) Unit(c, unit, bx + bw + UNIT_GAP, bl);
    }

    // Tap mark: a 2 px chevron at the right margin inside the invisible b0/b1 button (242,391,74,25).
    static void TapMark(Canvas c, double lvl) {
        int cx = MR - 6, cy = 403; // chevron tip at (MR, 403)
        for (int i = 0; i <= 5; i++) {
            for (int t = 0; t < 2; t++) {
                c.Set(cx + i + t, cy - 5 + i, lvl);
                c.Set(cx + i + t, cy + 5 - i, lvl);
            }
        }
    }

    static Mask Icon(int pic, Rectangle search, bool solid) {
        var m = Mask.FromOrig(Path.Combine(WORK, string.Format(@"pics\orig\pic_{0}.png", pic)));
        var r = m.BBox(search.X, search.Y, search.Width, search.Height, 0.3);
        var crop = m.Crop(r.X - 2, r.Y - 2, r.Width + 4, r.Height + 4);
        return solid ? crop.Solidify(0.35, 1).Trim(0.5) : crop.Levels(0.1, 0.9).Trim(0.15);
    }

    // ---- pages ----
    public static Canvas Overview() {
        var c = new Canvas(320, 420);
        Header(c);
        Row(c, "Boost Pressure", "kPa", 212, 83, 58);
        Row(c, "Oil Pressure", "bar", 212, 133, 58);
        Row(c, "Oil Temp", "°C", 212, 181, 58);
        Row(c, "Intake Air Temp", "°C", 212, 230, 58);
        Row(c, "Lambda", "λ", 212, 279, 58);
        Row(c, "Ethanol Content", "%", 212, 327, 58);
        // group rules: pressures | temperatures | mixture (midway between the ink of adjacent rows)
        HRule(c, 170, ML, MR, DIM);
        HRule(c, 268, ML, MR, DIM);
        TapMark(c, DIM);
        return c;
    }

    const int HERO_LABEL_BASE = 97;  // hero label baseline (font 0)
    const int SECTION_RULE = 205;    // rule between hero and secondary rows

    static Canvas Detail(string title, Mask icon) {
        var c = new Canvas(320, 420);
        Header(c);
        Label(c, title, HERO_LABEL_BASE);
        // page icon, right-aligned to the margin, top on the hero label's cap line
        c.Mask(icon.V, icon.W, icon.H, MR - icon.W, 62, DIM);
        HRule(c, SECTION_RULE, ML, MR, DIM);
        TapMark(c, DIM);
        return c;
    }

    public static Canvas Boost() {
        var c = Detail("Boost Pressure", Icon(92, new Rectangle(200, 62, 115, 90), false));
        Row(c, "Boost Target", "kPa", 210, 228, 58);
        Row(c, "Intake Air Temp", "°C", 210, 279, 58);
        Row(c, "Oil Temp", "°C", 210, 329, 58);
        Keep(c, 156, 142, 66, 30); // t0 "kPa" text component
        Keep(c, 21, 106, 132, 81);
        return c;
    }

    public static Canvas Lambda() {
        var c = Detail("Lambda", Icon(93, new Rectangle(200, 62, 115, 90), false));
        Row(c, "Lambda Target", "λ", 198, 226, 70);
        Row(c, "Short Term Trim", "%", 210, 279, 58);
        Row(c, "Boost Pressure", "kPa", 210, 330, 58);
        Keep(c, 21, 106, 152, 81);
        return c;
    }

    public static Canvas OilTemp() {
        var c = Detail("Oil Temp", Icon(94, new Rectangle(200, 62, 115, 90), false));
        Row(c, "Oil Pressure", "bar", 210, 227, 58);
        Row(c, "Coolant Temp", "°C", 210, 278, 58);
        Row(c, "Throttle Position", "%", 210, 327, 58);
        Keep(c, 21, 106, 132, 81);
        Keep(c, 156, 120, 22, 23); // p1 (°C picture)
        return c;
    }

    // Value boxes must be pure black in the background.
    static void Keep(Canvas c, int x, int y, int w, int h) { c.Clear(x, y, w, h); }

    // Warning pattern: full-width red field with knocked-out two-line message, icon in full red below.
    const int FIELD_TOP = 16, FIELD_H = 104;
    public static Canvas Warning(string line1, string line2, int pic, bool solid) {
        var c = new Canvas(320, 420);
        c.Fill(0, FIELD_TOP, 320, FIELD_H, INK);
        // two 35 px lines, caps 20 px tall, 18 px apart, optically centred in the field
        int capH = 26 - 6 + 1;          // caps rows 6..26 of font 1
        int gap = 14;
        int block = capH * 2 + gap;
        int top = FIELD_TOP + (FIELD_H - block) / 2 - 6; // cell top of line 1
        c.Text(F1, line1, ML, top, 0, INK, true, 1);
        c.Text(F1, line2, ML, top + capH + gap, 0, INK, true, 1);
        var icon = Icon(pic, new Rectangle(0, 70, 320, 300), solid);
        int areaTop = FIELD_TOP + FIELD_H, areaBot = 391;
        int ix = (320 - icon.W) / 2, iy = areaTop + (areaBot - areaTop - icon.H) / 2;
        c.Mask(icon.V, icon.W, icon.H, ix, iy, INK);
        TapMark(c, DIM);
        return c;
    }

    // pic 100: °C mark for page_oiltemp (22x23), font-0 'C' plus a 2 px ring; ink top at row 2 = hero digit cap line (y 122).
    public static Canvas DegC() {
        var c = new Canvas(22, 23);
        // ring: 6x6 outer, 2 px stroke
        int rx = 0, ry = 2;
        int[,] ring = { {0,1,1,1,1,0},{1,1,1,1,1,1},{1,1,0,0,1,1},{1,1,0,0,1,1},{1,1,1,1,1,1},{0,1,1,1,1,0} };
        for (int j = 0; j < 6; j++) for (int i = 0; i < 6; i++) if (ring[j, i] == 1) c.Set(rx + i, ry + j, INK);
        c.Text(F0, "C", 8, ry - 5, 0, INK, false, 0); // caps rows 5..17 -> ink rows 2..14
        return c;
    }

    // ---- previews ----
    public static Canvas Preview(Canvas bg, Action<Canvas> values) {
        var p = new Canvas(320, 480);
        Array.Copy(bg.L, p.L, bg.L.Length);
        values(p);
        // dead zone (hidden by the mount): dashed 2 px outline, preview only
        for (int x = 0; x < 320; x++) if ((x / 6) % 2 == 0) { p.Set(x, 421, DIM); p.Set(x, 422, DIM); p.Set(x, 477, DIM); p.Set(x, 478, DIM); }
        for (int y = 421; y < 479; y++) if ((y / 6) % 2 == 0) { p.Set(1, y, DIM); p.Set(2, y, DIM); p.Set(317, y, DIM); p.Set(318, y, DIM); }
        return p;
    }

    static void N(Canvas p, ZiFont f, string s, int x, int y, int w, int h, int xcen) { p.NumberBox(f, s, x, y, w, h, xcen, 1); }

    public static void Build() {
        string bgDir = Path.Combine(WORK, @"design\bg"), pv = Path.Combine(WORK, @"design\preview");
        var ov = Overview(); ov.Save(Path.Combine(bgDir, "pic_91.png"));
        var bo = Boost(); bo.Save(Path.Combine(bgDir, "pic_92.png"));
        var la = Lambda(); la.Save(Path.Combine(bgDir, "pic_93.png"));
        var ot = OilTemp(); ot.Save(Path.Combine(bgDir, "pic_94.png"));
        var kn = Warning("KNOCK", "DETECTED", 95, true); kn.Save(Path.Combine(bgDir, "pic_95.png"));
        var oe = Warning("OIL TEMP", "HIGH", 96, true); oe.Save(Path.Combine(bgDir, "pic_96.png"));
        var ce = Warning("COOLANT TEMP", "HIGH", 97, true); ce.Save(Path.Combine(bgDir, "pic_97.png"));
        var br = Warning("BRAKE", "CHECK", 98, true); br.Save(Path.Combine(bgDir, "pic_98.png"));
        var op = Warning("OIL PRESSURE", "LOW", 99, false); op.Save(Path.Combine(bgDir, "pic_99.png"));
        var dc = DegC(); dc.Save(Path.Combine(bgDir, "pic_100.png"));

        Preview(ov, p => { N(p, F1, "152", 212, 83, 58, 30, 2); N(p, F1, "3.2", 212, 133, 58, 30, 2); N(p, F1, "96", 212, 181, 58, 30, 2);
                           N(p, F1, "34", 212, 230, 58, 30, 2); N(p, F1, "0.95", 212, 279, 58, 30, 2); N(p, F1, "0", 212, 327, 58, 30, 2); })
            .Save(Path.Combine(pv, "page_overview.png"));
        Preview(bo, p => { N(p, F2, "152", 21, 106, 132, 81, 2); p.NumberBox(F0, "kPa", 156, 142, 66, 30, 0, 2);
                           N(p, F1, "160", 210, 228, 58, 30, 2); N(p, F1, "34", 210, 279, 58, 30, 2); N(p, F1, "96", 210, 329, 58, 30, 2); })
            .Save(Path.Combine(pv, "page_boost.png"));
        Preview(la, p => { N(p, F2, "0.95", 21, 106, 152, 81, 0); N(p, F1, "0.92", 198, 226, 70, 30, 2);
                           N(p, F1, "-3", 210, 279, 58, 30, 2); N(p, F1, "152", 210, 330, 58, 30, 2); })
            .Save(Path.Combine(pv, "page_lamda.png"));
        Preview(ot, p => { N(p, F2, "96", 21, 106, 132, 81, 2);
                           for (int j = 0; j < 23; j++) for (int i = 0; i < 22; i++) p.Put(156 + i, 120 + j, dc.L[j * 22 + i]);
                           N(p, F1, "3.2", 210, 227, 58, 30, 2); N(p, F1, "88", 210, 278, 58, 30, 2); N(p, F1, "42", 210, 327, 58, 30, 2); })
            .Save(Path.Combine(pv, "page_oiltemp.png"));
        Preview(kn, p => { }).Save(Path.Combine(pv, "page_knock.png"));
        Preview(oe, p => { }).Save(Path.Combine(pv, "page_oiltempe.png"));
        Preview(ce, p => { }).Save(Path.Combine(pv, "page_clte.png"));
        Preview(br, p => { }).Save(Path.Combine(pv, "page_brake.png"));
        Preview(op, p => { }).Save(Path.Combine(pv, "page_oiler.png"));
    }
}
