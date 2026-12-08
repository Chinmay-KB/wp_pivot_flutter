// Calibration stage (#136, plan gate 2 / tracker #128): an in-app PlaneProjection flip and a slide of the
// same marker art, driven from the UI thread so the ground truth is exact by construction, and logged
// through the FidelityProbe. The tracker is run on captured frames of this stage; its output is compared
// with the ground truth below, which measures tracker error under the real capture path and the
// host-to-guest clock offset and jitter.
//
// Ground truth, three records (they share the same commanded value, so they are not independent;
// what differs is how each reaches the analysis):
//   1. probe_events.csv, one "calib_tick" row per CompositionTarget.Rendering tick:
//        i=<tick>;anim_ms=<ms since start>;phase=rest0|anim|rest1;p=<eased progress 0..1>;...
//      plus "calib_start" (parameters) and "calib_end". Times are the probe's guest clock.
//   2. The code strip: the tick index i, 12 bits Gray-coded, white = 1, black = 0, least significant bit
//      on the left, 16 px squares at x = 28 + 20 * bit, y = 28, drawn in the same pass that sets the pose.
//      Every captured frame therefore names the tick it shows, with no host clock involved.
//   3. probe_values.csv: for the slide, the probe tracks translate_y of Root/SlideOld and Root/SlideNew
//      natively (they have a TranslateTransform RenderTransform).
// The flip is a PlaneProjection, which the probe does not track: source 1 and 2 carry it.
//
// UNVERIFIED (built, not run): that the pose set in a tick is composited in the same frame as the code
// strip. That is exactly what the calibration measures; do not assume it.
using System;
using System.Globalization;
using System.Text;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Shapes;

namespace LiveTilesReference
{
    public partial class MainPage
    {
        // Fixed, and logged in calib_start. The medium tile is drawn 210 px wide on a 480 wide screen (spike S0).
        const double CalibHoldMs = 750, CalibTile = 210;
        const int CodeBits = 12;

        sealed class CalibRun
        {
            public string Kind, Ease;
            public double DurationMs;
            public System.Diagnostics.Stopwatch Clock;
            public int Tick;
        }

        CalibRun calib;

        /// Subscribed once, in the MainPage constructor, before the probe subscribes (it does so after the
        /// page loads). Rendering handlers run in subscription order, so the probe then reads translate_y
        /// after this handler set it, in the same tick as the calib_tick row. That order is an assumption
        /// until a capture shows it: if the probe's rows lag calib_tick by one tick, it is wrong.
        void SubscribeCalibration() { CompositionTarget.Rendering += OnCalibrationTick; }
        Rectangle[] codeBits;
        static readonly Brush CodeOn = new SolidColorBrush(Colors.White), CodeOff = new SolidColorBrush(Colors.Black);

        /// action tag: calib_<flip|slide>_<duration ms>_<lin|cubic>
        bool TryCalibration(string action)
        {
            if (!action.StartsWith("calib_", StringComparison.Ordinal)) return false;
            var parts = action.Split('_');
            double ms;
            if (parts.Length != 4 || (parts[1] != "flip" && parts[1] != "slide") || (parts[3] != "lin" && parts[3] != "cubic")
                || !double.TryParse(parts[2], NumberStyles.Float, CultureInfo.InvariantCulture, out ms))
            {
                Log("unknown_action", action); Status.Text = "bad calibration action " + action;
                return true;
            }
            StartCalibration(parts[1], ms, parts[3]);
            return true;
        }

        void LoadCalibrationArt()
        {
            FlipFront.Source = Load("flip_front_m.png");
            FlipBack.Source = Load("flip_back_m.png");
            SlideOld.Source = Load("flip_front_m.png");
            SlideNew.Source = Load("flip_back_m.png");
        }

        void BuildCodeStrip()
        {
            if (codeBits != null) return;
            codeBits = new Rectangle[CodeBits];
            for (var b = 0; b < CodeBits; b++)
            {
                var r = new Rectangle { Width = 16, Height = 16, Fill = CodeOff };
                Canvas.SetLeft(r, 4 + 20 * b);       // 4 px inside the strip, which is at x = 24
                Canvas.SetTop(r, 4);
                CodeStrip.Children.Add(r);
                codeBits[b] = r;
            }
        }

        void StartCalibration(string kind, double durationMs, string ease)
        {
            if (calib != null) return;
            try { LoadCalibrationArt(); BuildCodeStrip(); }
            catch (Exception ex) { Report("calibration", "EXCEPTION " + ex.Message); return; }
            var flip = kind == "flip";
            FlipFront.Visibility = flip ? Visibility.Visible : Visibility.Collapsed;
            FlipBack.Visibility = Visibility.Collapsed;
            SlideViewport.Visibility = flip ? Visibility.Collapsed : Visibility.Visible;
            FrontProjection.RotationX = 0; BackProjection.RotationX = 0;
            SlideOldT.Y = 0; SlideNewT.Y = CalibTile;
            CalibStage.Visibility = Visibility.Visible;
            calib = new CalibRun { Kind = kind, Ease = ease, DurationMs = durationMs, Clock = System.Diagnostics.Stopwatch.StartNew() };
            Log("calib_start", string.Format(CultureInfo.InvariantCulture,
                "kind={0};duration_ms={1:R};ease={2};hold_ms={3:R};tile_px={4:R};code=gray{5};flip=front 0..90 deg then back -90..0 deg about the X axis through the tile centre;slide=old 0..-{4:R} and new +{4:R}..0 px in y",
                kind, durationMs, ease, CalibHoldMs, CalibTile, CodeBits));
        }

        static double Ease(string name, double x)
        {
            if (name != "cubic") return x;                       // lin
            return x < 0.5 ? 4 * x * x * x : 1 - Math.Pow(-2 * x + 2, 3) / 2;   // ease in-out cubic
        }

        void SetCode(int tick)
        {
            var gray = tick ^ (tick >> 1);
            for (var b = 0; b < CodeBits; b++) codeBits[b].Fill = ((gray >> b) & 1) == 1 ? CodeOn : CodeOff;
        }

        void OnCalibrationTick(object sender, EventArgs e)
        {
            var c = calib;
            if (c == null) return;
            var t = c.Clock.Elapsed.TotalMilliseconds;
            var anim = t - CalibHoldMs;
            var phase = anim < 0 ? "rest0" : anim < c.DurationMs ? "anim" : "rest1";
            var p = anim <= 0 ? 0 : anim >= c.DurationMs ? 1 : Ease(c.Ease, anim / c.DurationMs);
            SetCode(c.Tick);
            var detail = new StringBuilder();
            detail.AppendFormat(CultureInfo.InvariantCulture, "i={0};anim_ms={1:F3};phase={2};p={3:R}", c.Tick, anim, phase, p);
            if (c.Kind == "flip")
            {
                var theta = 180 * p;                              // half a turn: 0..90 front, 90..180 back
                var back = theta >= 90;
                var rotation = back ? theta - 180 : theta;
                FlipFront.Visibility = back ? Visibility.Collapsed : Visibility.Visible;
                FlipBack.Visibility = back ? Visibility.Visible : Visibility.Collapsed;
                var projection = back ? BackProjection : FrontProjection;
                projection.RotationX = rotation;
                detail.AppendFormat(CultureInfo.InvariantCulture, ";face={0};theta={1:R};rotation_x={2:R}",
                    back ? "back" : "front", theta, rotation);
                AppendMatrix(detail, projection);
            }
            else
            {
                SlideOldT.Y = -CalibTile * p;
                SlideNewT.Y = CalibTile * (1 - p);
                detail.AppendFormat(CultureInfo.InvariantCulture, ";old_y={0:R};new_y={1:R}", SlideOldT.Y, SlideNewT.Y);
            }
            probe.Mark("calib_tick", detail.ToString());
            c.Tick++;
            if (anim >= c.DurationMs + CalibHoldMs) FinishCalibration(c);
        }

        /// PlaneProjection.ProjectionMatrix, raw. Convention unverified: the tracker side decides how to apply it.
        static void AppendMatrix(StringBuilder sb, PlaneProjection projection)
        {
            var m = projection.ProjectionMatrix;
            sb.AppendFormat(CultureInfo.InvariantCulture,
                ";pm={0:R}|{1:R}|{2:R}|{3:R}|{4:R}|{5:R}|{6:R}|{7:R}|{8:R}|{9:R}|{10:R}|{11:R}|{12:R}|{13:R}|{14:R}|{15:R}",
                m.M11, m.M12, m.M13, m.M14, m.M21, m.M22, m.M23, m.M24, m.M31, m.M32, m.M33, m.M34, m.OffsetX, m.OffsetY, m.OffsetZ, m.M44);
        }

        void FinishCalibration(CalibRun c)
        {
            calib = null;
            // Collapse the stage so it does not swallow later taps (the buttons below become reachable again).
            CalibStage.Visibility = Visibility.Collapsed;
            Log("calib_end", string.Format(CultureInfo.InvariantCulture, "kind={0};ticks={1}", c.Kind, c.Tick));
            probe.Save();
            Status.Text = "calibration " + c.Kind + " done, " + c.Tick + " ticks";
        }
    }
}
