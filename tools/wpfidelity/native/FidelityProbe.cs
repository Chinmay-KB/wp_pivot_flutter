// wpfidelity native probe (#74). Linked into every tools/native_* fixture.
//
// Writes raw guest evidence to isolated storage; the host converter
// (tools/wpfidelity/wpfidelity/native.py) turns it into a reference pack.
//
//   probe_tree_initial.json  named-element tree on the last rendering tick before the first input (rest)
//   probe_tree_final.json    the same tree when the app closes (rest, after input)
//   probe_ticks.csv          t_ms of every CompositionTarget.Rendering tick
//   probe_values.csv         t_ms,key,property,value whenever a tracked value changes
//   probe_inputs.csv         t_ms,event,pointer,x,y from Touch.FrameReported
//   probe_events.csv         t_ms,name,detail marks from the fixture (Mark)
//   probe_platform.json      OS, toolkit, viewport, theme, accent, clock, counts, truncated
//
// Times are guest Stopwatch milliseconds since the probe attached; the host
// rebases them so the first touch-down is t = 0. Per-frame reads on the UI
// thread return true intermediate values for compositor animations (#69).
//
// Silverlight raises the promoted mouse and manipulation events, and can render a
// frame, before Touch.FrameReported reports the touch-down. A control that reacts on
// press (Slider, TiltEffect) has already moved by then (#114). So the rest tree is
// refreshed on every rendering tick until the page first sees input by any route,
// and probe_platform.json records when it was taken (initial_tree_ms).
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.IO.IsolatedStorage;
using System.Reflection;
using System.Text;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;
using Microsoft.Phone.Controls;

namespace WpFidelity
{
    public sealed class FidelityProbe
    {
        public const int ProbeVersion = 2;
        const int RowCap = 200000;
        static readonly CultureInfo Inv = CultureInfo.InvariantCulture;

        readonly PhoneApplicationPage page;
        readonly System.Diagnostics.Stopwatch clock = System.Diagnostics.Stopwatch.StartNew();
        readonly StringBuilder ticks = new StringBuilder("t_ms\n");
        readonly StringBuilder values = new StringBuilder("t_ms,key,property,value\n");
        readonly StringBuilder inputs = new StringBuilder("t_ms,event,pointer,x,y\n");
        readonly StringBuilder events = new StringBuilder("t_ms,name,detail\n");
        readonly List<Tracked> tracked = new List<Tracked>();
        string initialTree, finalTree;
        double initialTreeMs = double.NaN;
        bool inputSeen;
        int rows;
        bool truncated, attached;

        sealed class Tracked
        {
            public string Key;
            public UIElement Element;
            public double[] Last;
        }

        static readonly string[] TrackedProperties = { "translate_x", "translate_y", "scale_x", "scale_y", "rotate", "opacity" };

        readonly HashSet<string> instances;

        FidelityProbe(PhoneApplicationPage page, string[] instanceNames)
        {
            this.page = page;
            instances = new HashSet<string>(instanceNames);
        }

        /// Attach to a page. `instanceNames` are the x:Name of each control
        /// instance under test; element keys are "<instance>/<x:Name>", or
        /// "page/<x:Name>" outside every instance. Discovery runs after layout.
        public static FidelityProbe Attach(PhoneApplicationPage page, params string[] instanceNames)
        {
            var probe = new FidelityProbe(page, instanceNames);
            page.Loaded += (s, e) => probe.OnLoaded();
            return probe;
        }

        double Now() { return clock.Elapsed.TotalMilliseconds; }

        /// Record a fixture-specific event (for example a Checked handler).
        public void Mark(string name, string detail)
        {
            if (!Budget()) return;
            events.AppendFormat(Inv, "{0:F4},{1},{2}\n", Now(), Clean(name), Clean(detail));
        }

        void OnLoaded()
        {
            if (attached) return;
            attached = true;
            Touch.FrameReported += OnTouch;
            // handledEventsToo: the control under the finger marks these handled before they reach the page.
            page.AddHandler(UIElement.MouseLeftButtonDownEvent, new MouseButtonEventHandler((s, e) => InputStarted("mouse_down")), true);
            page.AddHandler(UIElement.ManipulationStartedEvent, new EventHandler<ManipulationStartedEventArgs>((s, e) => InputStarted("manipulation_started")), true);
            page.Dispatcher.BeginInvoke(() =>
            {
                Discover();
                CompositionTarget.Rendering += OnRendering;
                Mark("probe_ready", tracked.Count + " tracked");
            });
        }

        /// The first input by any route ends the rest phase: the rest tree stops refreshing.
        void InputStarted(string route)
        {
            if (inputSeen) return;
            inputSeen = true;
            if (initialTree == null) { initialTree = DumpTree(); initialTreeMs = Now(); }
            Mark("input_started", route);
        }

        bool Budget()
        {
            if (rows >= RowCap) { truncated = true; return false; }
            rows++;
            return true;
        }

        // ---- discovery -------------------------------------------------------------

        string InstanceOf(DependencyObject node)
        {
            for (var p = node; p != null; p = VisualTreeHelper.GetParent(p))
            {
                var fe = p as FrameworkElement;
                if (fe != null && instances.Contains(fe.Name)) return fe.Name;
            }
            return "page";
        }

        string KeyOf(FrameworkElement fe) { return InstanceOf(fe) + "/" + fe.Name; }

        void Discover()
        {
            var seen = new HashSet<string>();
            Walk(page, node =>
            {
                var fe = node as FrameworkElement;
                if (fe == null || string.IsNullOrEmpty(fe.Name)) return;
                string key = KeyOf(fe);
                if (!seen.Add(key)) return;  // first occurrence wins; duplicates are reported in the tree dump
                tracked.Add(new Tracked { Key = key, Element = fe, Last = Read(fe) });
            });
        }

        static void Walk(DependencyObject node, Action<DependencyObject> visit)
        {
            visit(node);
            int n = VisualTreeHelper.GetChildrenCount(node);
            for (int i = 0; i < n; i++) Walk(VisualTreeHelper.GetChild(node, i), visit);
        }

        // translate_x, translate_y, scale_x, scale_y, rotate, opacity
        static double[] Read(UIElement el)
        {
            var v = new double[] { 0, 0, 1, 1, 0, el.Opacity };
            Accumulate(el.RenderTransform, v);
            return v;
        }

        static void Accumulate(Transform t, double[] v)
        {
            var tt = t as TranslateTransform;
            if (tt != null) { v[0] += tt.X; v[1] += tt.Y; return; }
            var st = t as ScaleTransform;
            if (st != null) { v[2] *= st.ScaleX; v[3] *= st.ScaleY; return; }
            var rt = t as RotateTransform;
            if (rt != null) { v[4] += rt.Angle; return; }
            var ct = t as CompositeTransform;
            if (ct != null) { v[0] += ct.TranslateX; v[1] += ct.TranslateY; v[2] *= ct.ScaleX; v[3] *= ct.ScaleY; v[4] += ct.Rotation; return; }
            var g = t as TransformGroup;
            if (g != null) foreach (var child in g.Children) Accumulate(child, v);
        }

        // ---- per-frame logger --------------------------------------------------------

        void OnRendering(object sender, EventArgs e)
        {
            double t = Now();
            if (!inputSeen) { initialTree = DumpTree(); initialTreeMs = t; }
            if (!Budget()) return;
            ticks.AppendFormat(Inv, "{0:F4}\n", t);
            foreach (var item in tracked)
            {
                var now = Read(item.Element);
                for (int i = 0; i < now.Length; i++)
                {
                    if (now[i] == item.Last[i]) continue;
                    if (!Budget()) return;
                    values.AppendFormat(Inv, "{0:F4},{1},{2},{3:R}\n", t, item.Key, TrackedProperties[i], now[i]);
                }
                item.Last = now;
            }
        }

        void OnTouch(object sender, TouchFrameEventArgs args)
        {
            double t = Now();
            foreach (var point in args.GetTouchPoints(page))
            {
                if (point.Action == TouchAction.Down) InputStarted("touch_down");
                if (!Budget()) return;
                inputs.AppendFormat(Inv, "{0:F4},{1},{2},{3:R},{4:R}\n", t, point.Action.ToString().ToLowerInvariant(),
                    point.TouchDevice.Id, point.Position.X, point.Position.Y);
            }
        }

        // ---- tree dump ----------------------------------------------------------------

        string DumpTree()
        {
            var sb = new StringBuilder("[");
            bool first = true;
            var counters = new Dictionary<string, int>();
            Walk(page, node =>
            {
                var fe = node as FrameworkElement;
                if (fe == null) return;
                bool named = !string.IsNullOrEmpty(fe.Name);
                var text = fe as TextBlock;
                if (!named && text == null) return;
                string owner = NamedAncestor(fe);
                string key;
                if (named) key = KeyOf(fe);
                else
                {
                    int n;
                    counters.TryGetValue(owner, out n);
                    counters[owner] = n + 1;
                    key = owner + "~TextBlock#" + n;
                }
                Rect r;
                try { r = fe.TransformToVisual(page).TransformBounds(new Rect(0, 0, fe.ActualWidth, fe.ActualHeight)); }
                catch (ArgumentException) { return; }
                if (!first) sb.Append(',');
                first = false;
                var v = Read(fe);
                sb.Append("{\"key\":").Append(J(key)).Append(",\"owner\":").Append(J(owner))
                  .Append(",\"type\":").Append(J(fe.GetType().Name))
                  .Append(",\"bounds\":[").Append(N(r.X)).Append(',').Append(N(r.Y)).Append(',').Append(N(r.Width)).Append(',').Append(N(r.Height)).Append(']')
                  .Append(",\"opacity\":").Append(N(fe.Opacity)).Append(",\"effective_opacity\":").Append(N(EffectiveOpacity(fe)))
                  .Append(",\"visible\":").Append(IsVisible(fe) ? "true" : "false")
                  .Append(",\"transform\":{\"translate_x\":").Append(N(v[0])).Append(",\"translate_y\":").Append(N(v[1]))
                  .Append(",\"scale_x\":").Append(N(v[2])).Append(",\"scale_y\":").Append(N(v[3])).Append(",\"rotate\":").Append(N(v[4])).Append('}');
                AppendBrushes(sb, fe);
                if (text != null) AppendText(sb, text);
                sb.Append('}');
            });
            return sb.Append(']').ToString();
        }

        string NamedAncestor(FrameworkElement fe)
        {
            for (DependencyObject p = VisualTreeHelper.GetParent(fe); p != null; p = VisualTreeHelper.GetParent(p))
            {
                var named = p as FrameworkElement;
                if (named != null && !string.IsNullOrEmpty(named.Name)) return KeyOf(named);
            }
            return "page/";
        }

        double EffectiveOpacity(UIElement el)
        {
            double o = 1;
            for (DependencyObject p = el; p != null && p != page; p = VisualTreeHelper.GetParent(p))
            {
                var u = p as UIElement;
                if (u != null) o *= u.Opacity;
            }
            return o;
        }

        bool IsVisible(UIElement el)
        {
            for (DependencyObject p = el; p != null && p != page; p = VisualTreeHelper.GetParent(p))
            {
                var u = p as UIElement;
                if (u != null && u.Visibility != Visibility.Visible) return false;
            }
            return true;
        }

        static void AppendBrushes(StringBuilder sb, FrameworkElement fe)
        {
            var border = fe as Border;
            var panel = fe as Panel;
            var control = fe as Control;
            var shape = fe as Shape;
            Brush background = border != null ? border.Background : panel != null ? panel.Background : control != null ? control.Background : null;
            if (background != null) sb.Append(",\"background\":").Append(J(Color(background)));
            if (shape != null && shape.Fill != null) sb.Append(",\"fill\":").Append(J(Color(shape.Fill)));
            Brush borderBrush = border != null ? border.BorderBrush : control != null ? control.BorderBrush : shape != null ? shape.Stroke : null;
            if (borderBrush != null)
            {
                Thickness th = border != null ? border.BorderThickness : control != null ? control.BorderThickness
                    : new Thickness(shape.StrokeThickness);
                sb.Append(",\"border\":{\"color\":").Append(J(Color(borderBrush))).Append(",\"widths\":[")
                  .Append(N(th.Left)).Append(',').Append(N(th.Top)).Append(',').Append(N(th.Right)).Append(',').Append(N(th.Bottom)).Append("]}");
            }
            if (control != null && control.Foreground != null) sb.Append(",\"foreground\":").Append(J(Color(control.Foreground)));
        }

        void AppendText(StringBuilder sb, TextBlock text)
        {
            double? baseline = null;
            var prop = typeof(TextBlock).GetProperty("BaselineOffset");
            if (prop != null)
            {
                try
                {
                    var offset = (double)prop.GetValue(text, null);
                    baseline = text.TransformToVisual(page).Transform(new Point(0, offset)).Y;
                }
                catch (Exception) { }
            }
            sb.Append(",\"text\":{\"content\":").Append(J(text.Text))
              .Append(",\"font_family\":").Append(J(text.FontFamily == null ? null : text.FontFamily.Source))
              .Append(",\"font_size\":").Append(N(text.FontSize))
              .Append(",\"font_weight\":").Append(J(text.FontWeight.ToString()))
              .Append(",\"foreground\":").Append(J(Color(text.Foreground)))
              .Append(",\"baseline\":").Append(baseline.HasValue ? N(baseline.Value) : "null").Append('}');
        }

        static string Color(Brush brush)
        {
            var solid = brush as SolidColorBrush;
            if (solid == null) return brush == null ? null : brush.GetType().Name;
            var c = solid.Color;
            double o = brush.Opacity;
            byte a = (byte)Math.Round(c.A * o);
            return string.Format(Inv, "#{0:X2}{1:X2}{2:X2}{3:X2}", a, c.R, c.G, c.B);
        }

        // ---- save ----------------------------------------------------------------------

        /// Write everything to isolated storage. Call from Closing and Deactivated.
        public void Save()
        {
            finalTree = DumpTree();
            var app = Application.Current.Resources;
            string accent = app.Contains("PhoneAccentColor") ? ColorOf((System.Windows.Media.Color)app["PhoneAccentColor"]) : null;
            bool dark = app.Contains("PhoneDarkThemeVisibility") && (Visibility)app["PhoneDarkThemeVisibility"] == Visibility.Visible;
            string toolkit = null;
            foreach (var t in tracked)
            {
                var asm = t.Element.GetType().Assembly.FullName;
                if (asm.StartsWith("Microsoft.Phone.Controls.Toolkit", StringComparison.Ordinal)) { toolkit = asm; break; }
            }
            var platform = new StringBuilder("{")
                .Append("\"probe_version\":").Append(ProbeVersion)
                .Append(",\"os\":").Append(J(Environment.OSVersion.ToString()))
                .Append(",\"toolkit\":").Append(J(toolkit))
                .Append(",\"viewport\":[").Append(N(page.ActualWidth)).Append(',').Append(N(page.ActualHeight)).Append(']')
                .Append(",\"theme\":").Append(J(dark ? "dark" : "light"))
                .Append(",\"accent\":").Append(J(accent))
                .Append(",\"stopwatch_frequency\":").Append(System.Diagnostics.Stopwatch.Frequency)
                .Append(",\"tracked\":").Append(tracked.Count)
                .Append(",\"rows\":").Append(rows)
                .Append(",\"row_cap\":").Append(RowCap)
                .Append(",\"truncated\":").Append(truncated ? "true" : "false")
                .Append(",\"initial_tree_ms\":").Append(N(initialTreeMs))
                .Append(",\"saved_at_ms\":").Append(N(Now()))
                .Append('}').ToString();
            using (var store = IsolatedStorageFile.GetUserStoreForApplication())
            {
                Write(store, "probe_tree_initial.json", initialTree ?? finalTree);
                Write(store, "probe_tree_final.json", finalTree);
                Write(store, "probe_ticks.csv", ticks.ToString());
                Write(store, "probe_values.csv", values.ToString());
                Write(store, "probe_inputs.csv", inputs.ToString());
                Write(store, "probe_events.csv", events.ToString());
                Write(store, "probe_platform.json", platform);
            }
        }

        static void Write(IsolatedStorageFile store, string name, string text)
        {
            using (var writer = new StreamWriter(store.CreateFile(name))) writer.Write(text);
        }

        // ---- formatting -----------------------------------------------------------------

        static string ColorOf(System.Windows.Media.Color c) { return string.Format(Inv, "#{0:X2}{1:X2}{2:X2}{3:X2}", c.A, c.R, c.G, c.B); }

        static string N(double v)
        {
            if (double.IsNaN(v) || double.IsInfinity(v)) return "null";
            return v.ToString("R", Inv);
        }

        static string Clean(string s) { return (s ?? "").Replace(',', ';').Replace('\n', ' ').Replace('\r', ' '); }

        static string J(string s)
        {
            if (s == null) return "null";
            var sb = new StringBuilder("\"");
            foreach (char c in s)
            {
                if (c == '"' || c == '\\') sb.Append('\\').Append(c);
                else if (c < ' ') sb.AppendFormat(Inv, "\\u{0:x4}", (int)c);
                else sb.Append(c);
            }
            return sb.Append('"').ToString();
        }
    }
}
