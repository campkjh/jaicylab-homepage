using System;
using System.Collections.Generic;
using System.IO;
using System.Windows;
using System.Windows.Media;

namespace JaicyDesk
{
    /// <summary>WPF 는 이모지를 흑백으로 그린다 → 윈도우 이모지 글꼴(Segoe UI Emoji)의 색 층(COLR/CPAL)을 직접 겹쳐 그린다</summary>
    static class Emoji
    {
        static bool _tried;
        static GlyphTypeface _face;
        static byte[] _d;
        static int _colr, _cpal;
        static readonly Dictionary<string, Drawing> Cache = new Dictionary<string, Drawing>();

        static int U16(int p) => (_d[p] << 8) | _d[p + 1];
        static int U32(int p) => (_d[p] << 24) | (_d[p + 1] << 16) | (_d[p + 2] << 8) | _d[p + 3];

        static void Open()
        {
            _tried = true;
            try
            {
                var path = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Fonts), "seguiemj.ttf");
                _d = File.ReadAllBytes(path);
                for (int i = 0, n = U16(4); i < n; i++)
                {
                    var r = 12 + i * 16;
                    var tag = "" + (char)_d[r] + (char)_d[r + 1] + (char)_d[r + 2] + (char)_d[r + 3];
                    if (tag == "COLR") _colr = U32(r + 8); else if (tag == "CPAL") _cpal = U32(r + 8);
                }
                if (_colr > 0 && _cpal > 0) _face = new GlyphTypeface(new Uri(path));
            }
            catch (Exception) { _face = null; }
        }

        public static Drawing Draw(string s)
        {
            if (Cache.TryGetValue(s, out var hit)) return hit;
            if (!_tried) Open();
            Drawing made = null;
            try { made = Build(s); } catch (Exception) { }
            return Cache[s] = made;
        }

        static Drawing Build(string s)
        {
            if (_face == null || s.Length == 0) return null;
            var cp = char.IsSurrogatePair(s, 0) ? char.ConvertToUtf32(s, 0) : s[0];
            if (!_face.CharacterToGlyphMap.TryGetValue(cp, out var g)) return null;
            int count = U16(_colr + 2), bases = _colr + U32(_colr + 4), layers = _colr + U32(_colr + 8), lo = 0, hi = count - 1, at = -1;
            while (lo <= hi) { var m = (lo + hi) / 2; var id = U16(bases + m * 6); if (id == g) { at = bases + m * 6; break; } if (id < g) lo = m + 1; else hi = m - 1; }
            if (at < 0) return null;
            int first = U16(at + 2), n = U16(at + 4), colors = _cpal + U32(_cpal + 8) + U16(_cpal + 12) * 4;
            var all = new DrawingGroup();
            for (var i = 0; i < n; i++)
            {
                int l = layers + (first + i) * 4, c = U16(l + 2);
                var p = colors + c * 4;   // B G R A
                var b = c == 0xFFFF ? (Brush)C.Ink : new SolidColorBrush(Color.FromArgb(_d[p + 3], _d[p + 2], _d[p + 1], _d[p]));
                all.Children.Add(new GeometryDrawing(b, null, _face.GetGlyphOutline((ushort)U16(l), 100, 100)));
            }
            all.Freeze();
            return all.Bounds.IsEmpty ? null : all;
        }
    }
}
