using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace JaicyDesk
{
    /// <summary>
    /// 그려 둔 쪽들을 PDF 파일로 — 글자는 글꼴의 외곽선 그대로(키워도 또렷하다), 같은 글자는 한 번만 담는다.
    /// 프린터 드라이버나 외부 부품을 쓰지 않는다.
    /// </summary>
    sealed class Pdf
    {
        readonly List<byte[]> _objects = new List<byte[]>();
        readonly Dictionary<string, int> _glyphs = new Dictionary<string, int>(); readonly Dictionary<BitmapSource, int> _images = new Dictionary<BitmapSource, int>();
        HashSet<int> _used;
        static string N(double v) => Math.Round(v, 3).ToString("0.###", CultureInfo.InvariantCulture);
        static byte[] B(string s) => Encoding.GetEncoding(28591).GetBytes(s);
        int Add(byte[] b) { _objects.Add(b); return _objects.Count; }

        static byte[] Zip(byte[] raw)
        {
            using (var m = new MemoryStream())
            {
                m.WriteByte(0x78); m.WriteByte(0x9C);
                using (var d = new DeflateStream(m, CompressionLevel.Optimal, true)) d.Write(raw, 0, raw.Length);
                uint a = 1, b = 0; foreach (var x in raw) { a = (a + x) % 65521; b = (b + a) % 65521; }
                var c = b << 16 | a; m.WriteByte((byte)(c >> 24)); m.WriteByte((byte)(c >> 16)); m.WriteByte((byte)(c >> 8)); m.WriteByte((byte)c);
                return m.ToArray();
            }
        }
        int Stream(string dict, byte[] raw) { var z = Zip(raw); return Add(B($"<< {dict} /Filter /FlateDecode /Length {z.Length} >>\nstream\n").Concat(z).Concat(B("\nendstream")).ToArray()); }

        static void Path(StringBuilder s, Geometry g)
        {
            var p = PathGeometry.CreateFromGeometry(g);
            if (p.Figures.Any(f => f.Segments.Any(x => x is ArcSegment))) p = g.GetFlattenedPathGeometry(.02, ToleranceType.Absolute);
            string P(Point a) => N(a.X) + " " + N(a.Y) + " ";
            foreach (var f in p.Figures)
            {
                s.Append(P(f.StartPoint)).Append("m "); var at = f.StartPoint;
                void Line(Point a) { s.Append(P(a)).Append("l "); at = a; }
                void Cubic(Point a, Point b, Point c) { s.Append(P(a)).Append(P(b)).Append(P(c)).Append("c "); at = c; }
                void Quad(Point a, Point c) => Cubic(at + (a - at) * 2 / 3, c + (a - c) * 2 / 3, c);
                foreach (var x in f.Segments)
                {
                    if (x is LineSegment l) Line(l.Point);
                    else if (x is PolyLineSegment pl) foreach (var a in pl.Points) Line(a);
                    else if (x is BezierSegment b) Cubic(b.Point1, b.Point2, b.Point3);
                    else if (x is PolyBezierSegment pb) for (var i = 0; i + 2 < pb.Points.Count; i += 3) Cubic(pb.Points[i], pb.Points[i + 1], pb.Points[i + 2]);
                    else if (x is QuadraticBezierSegment q) Quad(q.Point1, q.Point2);
                    else if (x is PolyQuadraticBezierSegment pq) for (var i = 0; i + 1 < pq.Points.Count; i += 2) Quad(pq.Points[i], pq.Points[i + 1]);
                }
                s.Append("h ");
            }
            s.Append(p.FillRule == FillRule.Nonzero ? "f\n" : "f*\n");
        }
        static void Fill(StringBuilder s, Brush b) { var c = b is SolidColorBrush x ? x.Color : Colors.Black; s.Append($"{N(c.R / 255.0)} {N(c.G / 255.0)} {N(c.B / 255.0)} rg\n"); }

        int Glyph(GlyphTypeface face, ushort index)
        {
            var key = face.GetHashCode() + ":" + face.FontUri + ":" + index;
            if (_glyphs.TryGetValue(key, out var id)) return id;
            var g = face.GetGlyphOutline(index, 1000, 1000); var s = new StringBuilder();
            if (g != null && !g.IsEmpty()) Path(s, g);
            return _glyphs[key] = s.Length == 0 ? 0 : Stream("/Type /XObject /Subtype /Form /BBox [-3000 -3000 6000 3000]", B(s.ToString()));
        }
        int Image(BitmapSource i)
        {
            if (_images.TryGetValue(i, out var id)) return id;
            var f = new FormatConvertedBitmap(i, PixelFormats.Rgb24, null, 0); var stride = f.PixelWidth * 3; var px = new byte[stride * f.PixelHeight]; f.CopyPixels(px, stride, 0);
            return _images[i] = Stream($"/Type /XObject /Subtype /Image /Width {f.PixelWidth} /Height {f.PixelHeight} /ColorSpace /DeviceRGB /BitsPerComponent 8", px);
        }

        void Walk(StringBuilder s, Drawing d)
        {
            if (d is DrawingGroup g)
            {
                s.Append("q\n"); if (g.Transform != null && !g.Transform.Value.IsIdentity) { var m = g.Transform.Value; s.Append($"{N(m.M11)} {N(m.M12)} {N(m.M21)} {N(m.M22)} {N(m.OffsetX)} {N(m.OffsetY)} cm\n"); }
                foreach (var c in g.Children) Walk(s, c); s.Append("Q\n");
            }
            else if (d is GeometryDrawing r && r.Brush != null) { Fill(s, r.Brush); Path(s, r.Geometry); }
            else if (d is ImageDrawing i && i.ImageSource is BitmapSource b) { var id = Image(b); _used.Add(id); s.Append($"q {N(i.Rect.Width)} 0 0 {N(-i.Rect.Height)} {N(i.Rect.X)} {N(i.Rect.Bottom)} cm /X{id} Do Q\n"); }
            else if (d is GlyphRunDrawing t)
            {
                var run = t.GlyphRun; Fill(s, t.ForegroundBrush); double x = run.BaselineOrigin.X, y = run.BaselineOrigin.Y, k = run.FontRenderingEmSize / 1000;
                for (var n = 0; n < run.GlyphIndices.Count; n++)
                {
                    var id = Glyph(run.GlyphTypeface, run.GlyphIndices[n]); var o = run.GlyphOffsets != null && run.GlyphOffsets.Count > n ? run.GlyphOffsets[n] : new Point();
                    if (id > 0) { _used.Add(id); s.Append($"q {k.ToString("0.######", CultureInfo.InvariantCulture)} 0 0 {k.ToString("0.######", CultureInfo.InvariantCulture)} {N(x + o.X)} {N(y - o.Y)} cm /X{id} Do Q\n"); }
                    x += run.AdvanceWidths[n];
                }
            }
        }

        public static byte[] Write(List<Drawing> pages, double width, double height, string title) => new Pdf().Go(pages, width, height, title);
        byte[] Go(List<Drawing> pages, double width, double height, string title)
        {
            const double w = 595.28, h = 841.89;
            Add(null); Add(null); // 1 = 차례, 2 = 쪽 묶음
            var info = Add(B("<< /Title <FEFF" + string.Concat(Encoding.BigEndianUnicode.GetBytes(title).Select(x => x.ToString("X2"))) + "> /Creator (JaicyLab) >>"));
            var ids = new List<int>();
            foreach (var p in pages)
            {
                _used = new HashSet<int>(); var s = new StringBuilder($"{(w / width).ToString("0.######", CultureInfo.InvariantCulture)} 0 0 {(-h / height).ToString("0.######", CultureInfo.InvariantCulture)} 0 {N(h)} cm\n"); Walk(s, p);
                var c = Stream("", B(s.ToString()));
                ids.Add(Add(B($"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {N(w)} {N(h)}] /Contents {c} 0 R /Resources << /XObject << {string.Join(" ", _used.Select(i => $"/X{i} {i} 0 R"))} >> >> >>")));
            }
            _objects[0] = B("<< /Type /Catalog /Pages 2 0 R >>"); _objects[1] = B($"<< /Type /Pages /Count {ids.Count} /Kids [{string.Join(" ", ids.Select(i => i + " 0 R"))}] >>");
            using (var m = new MemoryStream())
            {
                void Put(byte[] b) => m.Write(b, 0, b.Length);
                Put(B("%PDF-1.5\n%\u00e2\u00e3\u00cf\u00d3\n")); var at = new List<long>();
                for (var i = 0; i < _objects.Count; i++) { at.Add(m.Position); Put(B($"{i + 1} 0 obj\n")); Put(_objects[i]); Put(B("\nendobj\n")); }
                var x = m.Position; Put(B($"xref\n0 {at.Count + 1}\n0000000000 65535 f \n")); foreach (var a in at) Put(B($"{a:0000000000} 00000 n \n"));
                Put(B($"trailer\n<< /Size {at.Count + 1} /Root 1 0 R /Info {info} 0 R >>\nstartxref\n{x}\n%%EOF\n"));
                return m.ToArray();
            }
        }
    }
}
