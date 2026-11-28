// Spike for #69 (per-frame reads of animated values on the UI thread) and
// #70 (visual-state dump and storyboard seek). Throwaway code: the shared
// probe for real fixtures is #74.
using System;
using System.Collections;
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
using System.Windows.Media.Animation;
using Microsoft.Phone.Controls;

namespace FrameProbeSpike
{
    public partial class MainPage : PhoneApplicationPage
    {
        static readonly CultureInfo Inv = CultureInfo.InvariantCulture;
        static readonly double[] SeekPoints = { 0, 100, 250, 500, 750, 1000 };

        readonly System.Diagnostics.Stopwatch clock = System.Diagnostics.Stopwatch.StartNew();
        readonly StringBuilder frames = new StringBuilder("t_ms,rendering_ms\n");
        readonly StringBuilder values = new StringBuilder("t_ms,rendering_ms,key,x\n");
        readonly StringBuilder inputs = new StringBuilder("t_ms,event,id,x,y\n");
        readonly StringBuilder events = new StringBuilder("t_ms,event,detail\n");
        readonly StringBuilder seeks = new StringBuilder("step,method,seek_ms,t_ms,sync_x,tick1_x,tick2_x,tick3_x\n");
        readonly StringBuilder tree = new StringBuilder("key,type,x,y,w,h,opacity,cache_mode\n");
        string vsm = "[]";

        readonly List<KeyValuePair<string, TranslateTransform>> tracked = new List<KeyValuePair<string, TranslateTransform>>();
        int seekStep = -1;
        int pendingTicks;
        StringBuilder pendingRow;
        int rowCap = 400000;

        public MainPage()
        {
            InitializeComponent();
            Loaded += OnLoaded;
            App.SaveEvidence = Save;
        }

        void OnLoaded(object sender, RoutedEventArgs e)
        {
            Touch.FrameReported += RecordTouch;
            // Templates are applied after the first layout pass; defer discovery.
            Dispatcher.BeginInvoke(() =>
            {
                Discover();
                vsm = DumpVisualStates();
                DumpTree(LayoutRoot);
                CompositionTarget.Rendering += OnRendering;
                Mark("ready", tracked.Count + " tracked");
            });
        }

        double Now() { return clock.Elapsed.TotalMilliseconds; }

        void Mark(string name, string detail)
        {
            events.AppendFormat(Inv, "{0:F4},{1},{2}\n", Now(), name, (detail ?? "").Replace(',', ';').Replace('\n', ' '));
            Status.Text = name + " " + detail;
        }

        // ---- #69: per-frame logger ------------------------------------------------

        void OnRendering(object sender, EventArgs e)
        {
            double t = Now();
            double r = ((RenderingEventArgs)e).RenderingTime.TotalMilliseconds;
            if (frames.Length + values.Length > rowCap * 40) return;
            frames.AppendFormat(Inv, "{0:F4},{1:F4}\n", t, r);
            foreach (var pair in tracked)
                values.AppendFormat(Inv, "{0:F4},{1:F4},{2},{3:R}\n", t, r, pair.Key, pair.Value.X);
            if (pendingRow != null)
            {
                pendingRow.AppendFormat(Inv, ",{0:R}", SeekX.X);
                if (--pendingTicks == 0)
                {
                    seeks.Append(pendingRow.ToString()).Append('\n');
                    pendingRow = null;
                }
            }
        }

        static string InstanceOf(DependencyObject node)
        {
            for (var p = node; p != null; p = VisualTreeHelper.GetParent(p))
            {
                var ts = p as ToggleSwitch;
                if (ts != null) return ts.Name;
            }
            return "page";
        }

        void Discover()
        {
            var counts = new Dictionary<string, int>();
            Walk(LayoutRoot, node =>
            {
                var el = node as UIElement;
                if (el == null) return;
                var tt = el.RenderTransform as TranslateTransform;
                var group = el.RenderTransform as TransformGroup;
                if (tt == null && group != null)
                    foreach (var child in group.Children) { tt = child as TranslateTransform; if (tt != null) break; }
                if (tt == null) return;
                var fe = el as FrameworkElement;
                string name = fe != null && !string.IsNullOrEmpty(fe.Name) ? fe.Name : el.GetType().Name;
                string key = InstanceOf(el) + "/" + name;
                int n;
                counts[key] = n = counts.ContainsKey(key) ? counts[key] + 1 : 0;
                if (n > 0) key += "#" + n;
                tracked.Add(new KeyValuePair<string, TranslateTransform>(key, tt));
            });
        }

        static void Walk(DependencyObject node, Action<DependencyObject> visit)
        {
            visit(node);
            int n = VisualTreeHelper.GetChildrenCount(node);
            for (int i = 0; i < n; i++) Walk(VisualTreeHelper.GetChild(node, i), visit);
        }

        void DumpTree(UIElement root)
        {
            Walk(root, node =>
            {
                var fe = node as FrameworkElement;
                if (fe == null || string.IsNullOrEmpty(fe.Name)) return;
                Point o;
                try { o = fe.TransformToVisual(this).Transform(new Point(0, 0)); }
                catch (ArgumentException) { return; }
                tree.AppendFormat(Inv, "{0}/{1},{2},{3:R},{4:R},{5:R},{6:R},{7:R},{8}\n", InstanceOf(fe), fe.Name, fe.GetType().Name,
                    o.X, o.Y, fe.ActualWidth, fe.ActualHeight, fe.Opacity, fe.CacheMode == null ? "none" : fe.CacheMode.GetType().Name);
            });
        }

        void NoCacheClick(object sender, RoutedEventArgs e)
        {
            int cleared = 0;
            Walk(LayoutRoot, node =>
            {
                var el = node as UIElement;
                if (el != null && el.CacheMode != null) { el.CacheMode = null; cleared++; }
            });
            Mark("nocache", cleared + " cleared");
        }

        // ---- #70: seek test ----------------------------------------------------------

        void PlayClick(object sender, RoutedEventArgs e)
        {
            SeekStory.Stop();
            SeekStory.Begin();
            Mark("play", "SeekStory free run");
        }

        void SeekClick(object sender, RoutedEventArgs e)
        {
            seekStep++;
            if (seekStep == 0)
            {
                SeekStory.Stop();
                SeekStory.Begin();
                SeekStory.Pause();
                Mark("seek_begin_pause", "");
            }
            int n = SeekPoints.Length;
            if (seekStep < 2 * n)
            {
                double ms = SeekPoints[seekStep % n];
                string method = seekStep < n ? "Seek" : "SeekAlignedToLastTick";
                if (seekStep < n) SeekStory.Seek(TimeSpan.FromMilliseconds(ms));
                else
                {
                    var m = typeof(Storyboard).GetMethod("SeekAlignedToLastTick");
                    if (m == null) method = "SeekAlignedToLastTick(missing)";
                    else m.Invoke(SeekStory, new object[] { TimeSpan.FromMilliseconds(ms) });
                }
                pendingRow = new StringBuilder();
                pendingRow.AppendFormat(Inv, "{0},{1},{2:R},{3:F4},{4:R}", seekStep, method, ms, Now(), SeekX.X);
                pendingTicks = 3;
                Mark("seek", method + " " + ms);
                return;
            }
            // After the owned-storyboard steps: try seeking a template state storyboard.
            Mark("state_seek", TryStateSeek());
        }

        string TryStateSeek()
        {
            var report = new StringBuilder();
            Walk(Wifi, node =>
            {
                var fe = node as FrameworkElement;
                if (fe == null) return;
                foreach (VisualStateGroup g in VisualStateManager.GetVisualStateGroups(fe))
                    foreach (VisualState s in g.States)
                    {
                        if (s.Storyboard == null || s.Name != "Checked") continue;
                        try
                        {
                            s.Storyboard.Begin();
                            s.Storyboard.Pause();
                            s.Storyboard.Seek(TimeSpan.FromMilliseconds(25));
                            report.Append(g.Name + "." + s.Name + ": ok state=" + s.Storyboard.GetCurrentState() + "; ");
                        }
                        catch (Exception ex) { report.Append(g.Name + "." + s.Name + ": " + ex.GetType().Name + " " + ex.Message + "; "); }
                    }
            });
            return report.Length == 0 ? "no Checked state found" : report.ToString();
        }

        // ---- #70: visual-state dump ---------------------------------------------------

        string DumpVisualStates()
        {
            var sb = new StringBuilder("[");
            bool first = true;
            Walk(LayoutRoot, node =>
            {
                var fe = node as FrameworkElement;
                if (fe == null) return;
                var groups = VisualStateManager.GetVisualStateGroups(fe);
                if (groups == null || groups.Count == 0) return;
                if (!first) sb.Append(',');
                first = false;
                sb.Append("{\"owner\":").Append(J(InstanceOf(fe) + "/" + (fe.Name ?? ""))).Append(",\"owner_type\":").Append(J(fe.GetType().Name))
                  .Append(",\"templated_parent\":").Append(J(TemplatedParentType(fe))).Append(",\"groups\":[");
                bool fg = true;
                foreach (VisualStateGroup g in groups)
                {
                    if (!fg) sb.Append(','); fg = false;
                    sb.Append("{\"name\":").Append(J(g.Name)).Append(",\"states\":[");
                    bool fs = true;
                    foreach (VisualState s in g.States)
                    {
                        if (!fs) sb.Append(','); fs = false;
                        sb.Append("{\"name\":").Append(J(s.Name)).Append(",\"storyboard\":").Append(Timeline(s.Storyboard)).Append('}');
                    }
                    sb.Append("],\"transitions\":[");
                    bool ft = true;
                    foreach (VisualTransition t in g.Transitions)
                    {
                        if (!ft) sb.Append(','); ft = false;
                        sb.Append("{\"from\":").Append(J(t.From)).Append(",\"to\":").Append(J(t.To))
                          .Append(",\"generated_duration_ms\":").Append(Dur(t.GeneratedDuration))
                          .Append(",\"generated_easing\":").Append(Easing(t.GeneratedEasingFunction))
                          .Append(",\"storyboard\":").Append(Timeline(t.Storyboard)).Append('}');
                    }
                    sb.Append("]}");
                }
                sb.Append("]}");
            });
            return sb.Append(']').ToString();
        }

        static string TemplatedParentType(FrameworkElement fe)
        {
            for (DependencyObject p = fe; p != null; p = VisualTreeHelper.GetParent(p))
                if (p is Control && p != fe) return p.GetType().Name;
            return null;
        }

        static string J(object v)
        {
            if (v == null) return "null";
            if (v is double) return double.IsNaN((double)v) || double.IsInfinity((double)v) ? "null" : ((double)v).ToString("R", Inv);
            if (v is bool) return (bool)v ? "true" : "false";
            if (v is int) return ((int)v).ToString(Inv);
            var s = v.ToString();
            var sb = new StringBuilder("\"");
            foreach (char c in s)
            {
                if (c == '"' || c == '\\') sb.Append('\\').Append(c);
                else if (c < ' ') sb.AppendFormat(Inv, "\\u{0:x4}", (int)c);
                else sb.Append(c);
            }
            return sb.Append('"').ToString();
        }

        static string Dur(Duration d) { return d.HasTimeSpan ? J(d.TimeSpan.TotalMilliseconds) : J(d.ToString()); }

        static string Nullable(double? v) { return v.HasValue ? J(v.Value) : "null"; }

        static string Easing(IEasingFunction f)
        {
            if (f == null) return "null";
            var sb = new StringBuilder("{\"type\":").Append(J(f.GetType().Name));
            foreach (var p in f.GetType().GetProperties(BindingFlags.Public | BindingFlags.Instance))
            {
                if (p.GetIndexParameters().Length > 0 || p.Name == "Dispatcher") continue;
                object value;
                try { value = p.GetValue(f, null); } catch (Exception) { continue; }
                sb.Append(',').Append(J(p.Name)).Append(':').Append(value is double || value is int || value is bool ? J(value) : J(value == null ? null : value.ToString()));
            }
            return sb.Append('}').ToString();
        }

        static string Timeline(Timeline tl)
        {
            if (tl == null) return "null";
            var sb = new StringBuilder("{\"type\":").Append(J(tl.GetType().Name))
                .Append(",\"target_name\":").Append(J(Storyboard.GetTargetName(tl)))
                .Append(",\"target_property\":").Append(J(Storyboard.GetTargetProperty(tl) == null ? null : Storyboard.GetTargetProperty(tl).Path))
                .Append(",\"duration_ms\":").Append(Dur(tl.Duration))
                .Append(",\"begin_ms\":").Append(tl.BeginTime.HasValue ? J(tl.BeginTime.Value.TotalMilliseconds) : "null");
            var sbd = tl as Storyboard;
            if (sbd != null)
            {
                sb.Append(",\"children\":[");
                for (int i = 0; i < sbd.Children.Count; i++) { if (i > 0) sb.Append(','); sb.Append(Timeline(sbd.Children[i])); }
                sb.Append(']');
            }
            var da = tl as DoubleAnimation;
            if (da != null)
                sb.Append(",\"from\":").Append(Nullable(da.From)).Append(",\"to\":").Append(Nullable(da.To))
                  .Append(",\"by\":").Append(Nullable(da.By)).Append(",\"easing\":").Append(Easing(da.EasingFunction));
            var ca = tl as ColorAnimation;
            if (ca != null)
                sb.Append(",\"from\":").Append(J(ca.From)).Append(",\"to\":").Append(J(ca.To)).Append(",\"easing\":").Append(Easing(ca.EasingFunction));
            var frames = KeyFrames(tl);
            if (frames != null) sb.Append(",\"key_frames\":").Append(frames);
            return sb.Append('}').ToString();
        }

        static string KeyFrames(Timeline tl)
        {
            var prop = tl.GetType().GetProperty("KeyFrames");
            if (prop == null) return null;
            var list = prop.GetValue(tl, null) as IEnumerable;
            if (list == null) return null;
            var sb = new StringBuilder("[");
            bool first = true;
            foreach (var k in list)
            {
                if (!first) sb.Append(','); first = false;
                var type = k.GetType();
                var keyTime = (KeyTime)type.GetProperty("KeyTime").GetValue(k, null);
                var value = type.GetProperty("Value").GetValue(k, null);
                sb.Append("{\"type\":").Append(J(type.Name))
                  .Append(",\"key_time_ms\":").Append(J(keyTime.TimeSpan.TotalMilliseconds))
                  .Append(",\"value\":").Append(value is double ? J(value) : J(value == null ? null : value.ToString()));
                var easing = type.GetProperty("EasingFunction");
                if (easing != null) sb.Append(",\"easing\":").Append(Easing(easing.GetValue(k, null) as IEasingFunction));
                var spline = type.GetProperty("KeySpline");
                if (spline != null)
                {
                    var ks = spline.GetValue(k, null) as KeySpline;
                    if (ks != null) sb.AppendFormat(Inv, ",\"key_spline\":[{0:R},{1:R},{2:R},{3:R}]", ks.ControlPoint1.X, ks.ControlPoint1.Y, ks.ControlPoint2.X, ks.ControlPoint2.Y);
                }
                sb.Append('}');
            }
            return sb.Append(']').ToString();
        }

        // ---- evidence ------------------------------------------------------------------

        void ToggleChecked(object sender, RoutedEventArgs args) { Mark("checked", ((FrameworkElement)sender).Name); }
        void ToggleUnchecked(object sender, RoutedEventArgs args) { Mark("unchecked", ((FrameworkElement)sender).Name); }

        void RecordTouch(object sender, TouchFrameEventArgs args)
        {
            foreach (var point in args.GetTouchPoints(this))
                inputs.AppendFormat(Inv, "{0:F4},{1},{2},{3:F4},{4:F4}\n", Now(), point.Action, point.TouchDevice.Id, point.Position.X, point.Position.Y);
        }

        void Save()
        {
            using (var store = IsolatedStorageFile.GetUserStoreForApplication())
            {
                Write(store, "frames.csv", frames.ToString());
                Write(store, "values.csv", values.ToString());
                Write(store, "inputs.csv", inputs.ToString());
                Write(store, "events.csv", events.ToString());
                Write(store, "seeks.csv", seeks.ToString());
                Write(store, "tree.csv", tree.ToString());
                Write(store, "vsm.json", vsm);
                Write(store, "platform.txt",
                    "os=" + Environment.OSVersion + "\n" +
                    "toolkit=" + typeof(ToggleSwitch).Assembly.FullName + "\n" +
                    "viewport=" + ActualWidth + "x" + ActualHeight + "\n" +
                    "stopwatch_frequency=" + System.Diagnostics.Stopwatch.Frequency + "\n" +
                    "tracked=" + tracked.Count + "\n");
            }
        }

        static void Write(IsolatedStorageFile store, string name, string text)
        {
            using (var writer = new StreamWriter(store.CreateFile(name))) writer.Write(text);
        }
    }
}
