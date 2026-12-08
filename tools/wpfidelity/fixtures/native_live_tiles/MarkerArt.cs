// Generated marker art for the live tile fixture (#125, #126, #136). Never Microsoft art.
//
// Medium and wide faces: a solid background colour, corner fiducials with
// distinct colours (cycle and People faces: TL white, TR yellow, BL cyan, BR
// black; flip faces: three G levels, see FlipStyle, no BR), white lines dividing
// a 3x3 grid, and the digits 1..9 in the cells. The centre cell shows the face
// label instead of 5 (F, B, F2, B2, C1..C9, P1..P9).
// Small faces (159 px source) and People photos (336 px source, drawn in 70 px
// and 140 px cells, spike S1) have no grid or digits: their strokes would fall
// under 2 px on screen. They carry larger fiducials and one big centre label.
// Channel values are 0x00, 0x80 or 0xF8 only, so every colour stays distinct
// after RGB565 quantisation; art_check.py verifies that, and that no stroke is
// thinner than 2 px at the 0.625 on-screen scale (336 px source -> 210 px).
// Iconic faces are white on transparent (the shell treats them as masks).
//
// All() is the single list of files: MainPage writes them to isolated storage
// and art_check/ArtDump.cs writes the same files on the host for art_check.py.
using System;
using System.Collections.Generic;
using System.IO;

namespace LiveTilesReference
{
    public static class MarkerArt
    {
        // WP8 tile image sizes; iconic icons are 202 (medium) and 110 (small).
        public const int Small = 159, Medium = 336, WideW = 691, WideH = 336, IconM = 202, IconS = 110;

        public const uint White = 0xFFFFFFFF, Yellow = 0xFFF8F800, Cyan = 0xFF00F8F8, Black = 0xFF000000, Clear = 0x00000000;
        // Flip faces follow the tracker's input rules (track.py: coverage from R, front/back from B): every opaque
// pixel has R = 0xF8, B = 0 on a front and 0xF8 on a back, and all content is in G, which takes four levels.
public const uint Front = 0xFFF80000, Front2 = 0xFFF8F800, Back = 0xFFF800F8, Back2 = 0xFFF8F8F8;
        static readonly int[] GLevels = { 0x00, 0x52, 0xA4, 0xF8 };

        /// The colours of one face: ink, three corner fiducials (TL, TR, BL) and the bottom right one (0 = none).
        public struct Style { public uint Ink, Tl, Tr, Bl, Br; }

        public static readonly Style Standard = new Style { Ink = White, Tl = White, Tr = Yellow, Bl = Cyan, Br = Black };

        /// Style of a flip face with background `bg` (see above): the other three G levels, farthest from the
        /// background first, are the ink (which is also the TL fiducial), TR and BL; BR is left out, so the
        /// orientation is the three distinct corners.
        static Style FlipStyle(uint bg)
        {
            var g = (int)((bg >> 8) & 0xFF);
            var b = bg & 0xFF;
            var others = new List<int>(GLevels);
            others.Remove(g);
            others.Sort((x, y) => Math.Abs(y - g).CompareTo(Math.Abs(x - g)));
            Func<int, uint> colour = level => 0xFF000000u | (0xF8u << 16) | ((uint)level << 8) | b;
            return new Style { Ink = colour(others[0]), Tl = colour(others[0]), Tr = colour(others[1]), Bl = colour(others[2]), Br = 0 };
        }
        public static readonly uint[] CycleColours =
        {
            0xFF800000, 0xFF00F800, 0xFF8000F8, 0xFFF88000, 0xFF008080, 0xFF0080F8, 0xFF808000, 0xFF800080, 0xFFF80080
        };
        public static readonly uint[] PeopleColours =
        {
            0xFFF8F880, 0xFF80F8F8, 0xFFF880F8, 0xFF80F880, 0xFFF88080, 0xFF8080F8, 0xFF808080, 0xFF00F880, 0xFF80F800
        };

        // 3x5 glyphs, rows top to bottom.
        static readonly Dictionary<char, string> Glyphs = new Dictionary<char, string>
        {
            {'0', "111101101101111"}, {'1', "010110010010111"}, {'2', "111001111100111"}, {'3', "111001111001111"},
            {'4', "101101111001001"}, {'5', "111100111001111"}, {'6', "111100111101111"}, {'7', "111001001001001"},
            {'8', "111101111101111"}, {'9', "111101111001111"}, {'F', "111100110100100"}, {'B', "110101110101110"},
            {'C', "111100100100111"}, {'P', "111101111100100"}, {'Q', "111101101111001"}, {'I', "111010010010111"},
            {'W', "101101101111101"}, {'S', "111100111001111"}, {'M', "101111101101101"},
        };

        public sealed class Canvas
        {
            public readonly int W, H;
            public readonly uint[] Px;
            public Canvas(int w, int h, uint fill) { W = w; H = h; Px = new uint[w * h]; for (var i = 0; i < Px.Length; i++) Px[i] = fill; }

            public void Fill(int x, int y, int w, int h, uint c)
            {
                for (var j = Math.Max(0, y); j < Math.Min(H, y + h); j++)
                    for (var i = Math.Max(0, x); i < Math.Min(W, x + w); i++) Px[j * W + i] = c;
            }

            public void Text(string s, int cx, int cy, int scale, uint c)
            {
                var width = s.Length * 4 * scale - scale;
                var x0 = cx - width / 2;
                var y0 = cy - 5 * scale / 2;
                for (var k = 0; k < s.Length; k++)
                {
                    string g;
                    if (!Glyphs.TryGetValue(s[k], out g)) continue;
                    for (var r = 0; r < 5; r++)
                        for (var q = 0; q < 3; q++)
                            if (g[r * 3 + q] == '1') Fill(x0 + (k * 4 + q) * scale, y0 + r * scale, scale, scale, c);
                }
            }
        }

        /// Every file the fixture needs, by name. Small faces use FaceSmall; everything else Face or Icon.
        public static IEnumerable<KeyValuePair<string, Canvas>> All()
        {
            foreach (var v in new[] { "", "2" })
            {
                var front = v == "" ? Front : Front2;
                var back = v == "" ? Back : Back2;
                yield return Entry("flip_front" + v + "_s.png", FaceSmall(Small, front, "F" + v, FlipStyle(front)));
                yield return Entry("flip_front" + v + "_m.png", Face(Medium, Medium, front, "F" + v, FlipStyle(front)));
                yield return Entry("flip_front" + v + "_w.png", Face(WideW, WideH, front, "F" + v, FlipStyle(front)));
                yield return Entry("flip_back" + v + "_m.png", Face(Medium, Medium, back, "B" + v, FlipStyle(back)));
                yield return Entry("flip_back" + v + "_w.png", Face(WideW, WideH, back, "B" + v, FlipStyle(back)));
            }
            for (var i = 1; i <= 9; i++)
            {
                yield return Entry("cycle_" + i + ".png", Face(WideW, WideH, CycleColours[i - 1], "C" + i, Standard));
                yield return Entry("people_" + i + ".png", FaceSmall(Medium, PeopleColours[i - 1], "P" + i, Standard));
            }
            yield return Entry("cycle_s.png", FaceSmall(Small, CycleColours[0], "CS", Standard));
            yield return Entry("icon_m.png", Icon(IconM, IconM, "I"));
            yield return Entry("icon_s.png", Icon(IconS, IconS, "I"));
        }

        static KeyValuePair<string, Canvas> Entry(string name, Canvas c) { return new KeyValuePair<string, Canvas>(name, c); }

        /// A small face, also used for People photos: fiducials a quarter of the width, inset by a quarter of
        /// that (so the outer corner does not touch the tile edge), no grid, one large centre label.
        public static Canvas FaceSmall(int size, uint background, string label, Style style)
        {
            var c = new Canvas(size, size, background);
            var f = size / 4;
            var inset = Math.Max(2, f / 4);
            c.Fill(inset, inset, f, f, style.Tl);
            c.Fill(size - inset - f, inset, f, f, style.Tr);
            c.Fill(inset, size - inset - f, f, f, style.Bl);
            if (style.Br != 0) c.Fill(size - inset - f, size - inset - f, f, f, style.Br);
            var scale = size / 16;                       // glyph height 5 * scale, about a third of the face
            if (label.Length > 1) scale = size / (4 * label.Length + 8);
            c.Text(label, size / 2, size / 2, scale, style.Ink);
            return c;
        }

        /// A coloured marker face: fiducials, 3x3 grid, digits, centre label.
        public static Canvas Face(int w, int h, uint background, string label, Style style)
        {
            var c = new Canvas(w, h, background);
            Decorate(c, label, style);
            return c;
        }

        /// An iconic face: white marks on transparent. Corner blocks (the bottom right one hollow, so
        /// orientation is readable) and one big centre label; every stroke is at least size / 20.
        public static Canvas Icon(int w, int h, string label)
        {
            var c = new Canvas(w, h, Clear);
            var f = h / 5;
            c.Fill(0, 0, f, f, White);
            c.Fill(w - f, 0, f, f, White);
            c.Fill(0, h - f, f, f, White);
            c.Fill(w - f, h - f, f, f, White);
            c.Fill(w - f + f / 4, h - f + f / 4, f - 2 * (f / 4), f - 2 * (f / 4), Clear);
            c.Text(label, w / 2, h / 2, Math.Max(2, h / 10), White);
            return c;
        }

        static void Decorate(Canvas c, string label, Style style)
        {
            var ink = style.Ink;
            int w = c.W, h = c.H;
            var t = Math.Max(2, h / 84);                 // grid line thickness
            for (var k = 1; k < 3; k++)
            {
                c.Fill(w * k / 3 - t / 2, 0, t, h, ink);
                c.Fill(0, h * k / 3 - t / 2, w, t, ink);
            }
            var f = Math.Max(8, h / 8);                  // fiducial size
            var inset = Math.Max(2, f / 4);
            var scale = Math.Max(2, h / 56);
            for (var r = 0; r < 3; r++)
                for (var q = 0; q < 3; q++)
                {
                    var n = r * 3 + q + 1;
                    var text = n == 5 ? label : n.ToString();
                    var s = n == 5 && label.Length > 1 ? Math.Max(2, scale * 2 / label.Length) : scale;
                    var cx = w * (2 * q + 1) / 6;
                    var cy = h * (2 * r + 1) / 6;
                    // A digit in a corner cell can overlap the corner fiducial when the face is square:
                    // move it sideways, towards the cell centre, until it clears the fiducial by two strokes.
                    var half = (text.Length * 4 * s - s) / 2;
                    if ((q == 0 || q == 2) && (r == 0 || r == 2))
                    {
                        var fiducialY = r == 0 ? inset : h - inset - f;
                        var overlapsY = cy + 5 * s / 2 > fiducialY && cy - 5 * s / 2 < fiducialY + f;
                        if (overlapsY && q == 0) cx = Math.Max(cx, inset + f + 2 * s + half);
                        if (overlapsY && q == 2) cx = Math.Min(cx, w - inset - f - 2 * s - half);
                    }
                    c.Text(text, cx, cy, s, ink);
                }
            c.Fill(inset, inset, f, f, style.Tl);
            c.Fill(w - inset - f, inset, f, f, style.Tr);
            c.Fill(inset, h - inset - f, f, f, style.Bl);
            if (style.Br != 0) c.Fill(w - inset - f, h - inset - f, f, f, style.Br);
        }

        // ---- PNG (RGBA, fixed-Huffman deflate with run matches) -------------------------

        public static byte[] Png(Canvas c)
        {
            var stride = 1 + c.W * 4;
            var raw = new byte[stride * c.H];
            for (var y = 0; y < c.H; y++)
            {
                raw[y * stride] = 0;
                for (var x = 0; x < c.W; x++)
                {
                    var p = c.Px[y * c.W + x];
                    var o = y * stride + 1 + x * 4;
                    raw[o] = (byte)(p >> 16); raw[o + 1] = (byte)(p >> 8); raw[o + 2] = (byte)p; raw[o + 3] = (byte)(p >> 24);
                }
            }
            var z = new List<byte> { 0x78, 0x01 };
            z.AddRange(Deflate(raw, stride));
            var adler = Adler32(raw);
            z.Add((byte)(adler >> 24)); z.Add((byte)(adler >> 16)); z.Add((byte)(adler >> 8)); z.Add((byte)adler);

            var ms = new MemoryStream();
            ms.Write(new byte[] { 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A }, 0, 8);
            var ihdr = new byte[13];
            Be(ihdr, 0, (uint)c.W); Be(ihdr, 4, (uint)c.H);
            ihdr[8] = 8; ihdr[9] = 6; ihdr[10] = 0; ihdr[11] = 0; ihdr[12] = 0;
            Chunk(ms, "IHDR", ihdr);
            Chunk(ms, "IDAT", z.ToArray());
            Chunk(ms, "IEND", new byte[0]);
            return ms.ToArray();
        }

        static void Be(byte[] b, int o, uint v) { b[o] = (byte)(v >> 24); b[o + 1] = (byte)(v >> 16); b[o + 2] = (byte)(v >> 8); b[o + 3] = (byte)v; }

        static void Chunk(Stream s, string type, byte[] data)
        {
            var len = new byte[4]; Be(len, 0, (uint)data.Length);
            s.Write(len, 0, 4);
            var td = new byte[4 + data.Length];
            for (var i = 0; i < 4; i++) td[i] = (byte)type[i];
            Array.Copy(data, 0, td, 4, data.Length);
            s.Write(td, 0, td.Length);
            var crc = new byte[4]; Be(crc, 0, Crc32(td));
            s.Write(crc, 0, 4);
        }

        static uint[] crcTable;
        static uint Crc32(byte[] data)
        {
            if (crcTable == null)
            {
                crcTable = new uint[256];
                for (uint n = 0; n < 256; n++)
                {
                    var c = n;
                    for (var k = 0; k < 8; k++) c = (c & 1) != 0 ? 0xEDB88320u ^ (c >> 1) : c >> 1;
                    crcTable[n] = c;
                }
            }
            var crc = 0xFFFFFFFFu;
            foreach (var b in data) crc = crcTable[(crc ^ b) & 0xFF] ^ (crc >> 8);
            return crc ^ 0xFFFFFFFFu;
        }

        static uint Adler32(byte[] data)
        {
            uint a = 1, b = 0;
            foreach (var x in data) { a = (a + x) % 65521; b = (b + a) % 65521; }
            return (b << 16) | a;
        }

        static readonly int[] LenBase = { 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258 };
        static readonly int[] LenExtra = { 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 };
        static readonly int[] DistBase = { 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577 };
        static readonly int[] DistExtra = { 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 };

        sealed class Bits
        {
            public readonly List<byte> Out = new List<byte>();
            uint buf; int n;
            public void Put(uint v, int count) { buf |= v << n; n += count; while (n >= 8) { Out.Add((byte)buf); buf >>= 8; n -= 8; } }
            public void Huff(uint code, int len) { uint r = 0; for (var i = 0; i < len; i++) r = (r << 1) | ((code >> i) & 1); Put(r, len); }
            public void Flush() { if (n > 0) Out.Add((byte)buf); buf = 0; n = 0; }
        }

        static void Sym(Bits b, int v)
        {
            if (v < 144) b.Huff((uint)(0x30 + v), 8);
            else if (v < 256) b.Huff((uint)(0x190 + v - 144), 9);
            else if (v < 280) b.Huff((uint)(v - 256), 7);
            else b.Huff((uint)(0xC0 + v - 280), 8);
        }

        static byte[] Deflate(byte[] data, int stride)
        {
            var b = new Bits();
            b.Put(1, 1); b.Put(1, 2);                    // final block, fixed Huffman
            var dists = new[] { 4, stride };
            var p = 0;
            while (p < data.Length)
            {
                int best = 0, bestD = 0;
                foreach (var d in dists)
                {
                    if (p < d || d > 32768) continue;
                    var l = 0;
                    while (l < 258 && p + l < data.Length && data[p + l] == data[p + l - d]) l++;
                    if (l > best) { best = l; bestD = d; }
                }
                if (best >= 3)
                {
                    var i = LenBase.Length - 1;
                    while (LenBase[i] > best) i--;
                    Sym(b, 257 + i);
                    if (LenExtra[i] > 0) b.Put((uint)(best - LenBase[i]), LenExtra[i]);
                    var j = DistBase.Length - 1;
                    while (DistBase[j] > bestD) j--;
                    b.Huff((uint)j, 5);
                    if (DistExtra[j] > 0) b.Put((uint)(bestD - DistBase[j]), DistExtra[j]);
                    p += best;
                }
                else { Sym(b, data[p]); p++; }
            }
            Sym(b, 256);
            b.Flush();
            return b.Out.ToArray();
        }
    }
}
