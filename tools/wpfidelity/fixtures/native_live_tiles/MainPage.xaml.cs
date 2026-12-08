using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.IO.IsolatedStorage;
using System.Linq;
using System.Text;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media.Imaging;
using System.Windows.Navigation;
using Microsoft.Phone.Controls;
using Microsoft.Phone.Shell;

namespace LiveTilesReference
{
    public partial class MainPage : PhoneApplicationPage
    {
        const string Dir = "Shared/ShellContent/";
        const string ArtVersion = "art-v1";
        const int Small = 159, Medium = 336, WideW = 691, WideH = 336, IconM = 202, IconS = 110;

        readonly WpFidelity.FidelityProbe probe;
        readonly System.Diagnostics.Stopwatch clock = System.Diagnostics.Stopwatch.StartNew();
        bool ranQueryAction;

        public MainPage()
        {
            InitializeComponent();
            probe = WpFidelity.FidelityProbe.Attach(this, "Root");
            App.SaveEvidence = () => probe.Save();
            Loaded += (sender, args) => OnFirstLoaded();
        }

        bool loadedOnce;
        void OnFirstLoaded()
        {
            if (loadedOnce) return;
            loadedOnce = true;
            Run("ensure_art", () => EnsureArt(false));
            ShowPreview();
        }

        protected override void OnNavigatedTo(NavigationEventArgs e)
        {
            base.OnNavigatedTo(e);
            string action;
            // Launch URI driving: /MainPage.xaml?action=<tag> runs that action once (secondary tiles open ?tile=<kind>).
            if (!ranQueryAction && NavigationContext.QueryString.TryGetValue("action", out action))
            {
                ranQueryAction = true;
                Dispatcher.BeginInvoke(() => Do(action));
            }
            string tile;
            if (NavigationContext.QueryString.TryGetValue("tile", out tile)) Log("opened_from_tile", tile);
        }

        void OnAction(object sender, RoutedEventArgs e) { Do((string)((FrameworkElement)sender).Tag); }

        void Do(string action)
        {
            switch (action)
            {
                case "pin_flip": Run(action, () => Pin("flip", FlipData(false), true)); break;
                case "pin_cycle": Run(action, () => Pin("cycle", CycleData(false), true)); break;
                case "pin_iconic": Run(action, () => Pin("iconic", IconicData(0), true)); break;
                case "unpin_all": Run(action, UnpinAll); break;
                case "update_flip": Run(action, () => UpdateFlip()); break;
                case "update_flip_exit": Run(action, () => { var r = UpdateFlip(); Log("terminate", "after update"); probe.Save(); Application.Current.Terminate(); return r; }); break;
                case "update_cycle": Run(action, UpdateCycle); break;
                case "update_iconic": Run(action, UpdateIconic); break;
                case "count_primary": Run(action, CountPrimary); break;
                case "contacts_add": Contacts.Add(this); break;
                case "contacts_clear": Contacts.Clear(this); break;
                case "queue": Run(action, WinRT.Queue); break;
                case "badge": Run(action, WinRT.Badge); break;
                case "peek": Run(action, WinRT.Peek); break;
                case "clear_winrt": Run(action, WinRT.Clear); break;
                case "regen_art": Run(action, () => { var r = EnsureArt(true); ShowPreview(); return r; }); break;
                default: Log("unknown_action", action); Status.Text = "unknown action " + action; break;
            }
        }

        // ---- logging -----------------------------------------------------------------

        /// Appends to isostore actions.csv immediately: ShellTile.Create leaves the app right after.
        public void Log(string name, string detail)
        {
            var line = string.Format(CultureInfo.InvariantCulture, "{0:F1},{1},{2},{3}\n", clock.Elapsed.TotalMilliseconds,
                DateTime.UtcNow.ToString("yyyy-MM-ddTHH:mm:ss.fffZ", CultureInfo.InvariantCulture), Clean(name), Clean(detail));
            probe.Mark(name, detail);
            try
            {
                using (var store = IsolatedStorageFile.GetUserStoreForApplication())
                using (var s = store.OpenFile("actions.csv", FileMode.Append, FileAccess.Write))
                {
                    if (s.Length == 0) { var h = Encoding.UTF8.GetBytes("t_ms,utc,name,detail\n"); s.Write(h, 0, h.Length); }
                    var b = Encoding.UTF8.GetBytes(line);
                    s.Write(b, 0, b.Length);
                }
            }
            catch (Exception) { }
        }

        static string Clean(string s) { return (s ?? "").Replace(',', ';').Replace('\n', ' ').Replace('\r', ' '); }

        public void Report(string action, string result)
        {
            Log(action + "_result", result);
            Status.Text = action + ": " + result;
        }

        void Run(string action, Func<string> body)
        {
            Log(action, "call");
            string result;
            try { result = "ok " + body(); }
            catch (Exception ex) { result = "EXCEPTION " + ex.GetType().Name + " 0x" + ex.HResult.ToString("X8") + " " + ex.Message; }
            Report(action, result);
        }

        // ---- art ---------------------------------------------------------------------

        static Uri Iso(string name) { return new Uri("isostore:/" + Dir + name, UriKind.Absolute); }

        static void Save(IsolatedStorageFile store, string name, MarkerArt.Canvas c)
        {
            var bytes = MarkerArt.Png(c);
            using (var s = store.CreateFile(Dir + name)) s.Write(bytes, 0, bytes.Length);
        }

        string EnsureArt(bool force)
        {
            using (var store = IsolatedStorageFile.GetUserStoreForApplication())
            {
                if (!force && store.FileExists(Dir + ArtVersion)) return "art present";
                if (!store.DirectoryExists("Shared")) store.CreateDirectory("Shared");
                if (!store.DirectoryExists(Dir)) store.CreateDirectory(Dir);
                var t = clock.Elapsed.TotalMilliseconds;
                foreach (var v in new[] { "", "2" })
                {
                    var front = v == "" ? MarkerArt.Front : MarkerArt.Front2;
                    var back = v == "" ? MarkerArt.Back : MarkerArt.Back2;
                    Save(store, "flip_front" + v + "_s.png", MarkerArt.Face(Small, Small, front, "F" + v));
                    Save(store, "flip_front" + v + "_m.png", MarkerArt.Face(Medium, Medium, front, "F" + v));
                    Save(store, "flip_front" + v + "_w.png", MarkerArt.Face(WideW, WideH, front, "F" + v));
                    Save(store, "flip_back" + v + "_m.png", MarkerArt.Face(Medium, Medium, back, "B" + v));
                    Save(store, "flip_back" + v + "_w.png", MarkerArt.Face(WideW, WideH, back, "B" + v));
                }
                for (var i = 1; i <= 9; i++)
                {
                    Save(store, "cycle_" + i + ".png", MarkerArt.Face(WideW, WideH, MarkerArt.CycleColours[i - 1], "C" + i));
                    Save(store, "people_" + i + ".png", MarkerArt.Face(Medium, Medium, MarkerArt.PeopleColours[i - 1], "P" + i));
                }
                Save(store, "cycle_s.png", MarkerArt.Face(Small, Small, MarkerArt.CycleColours[0], "CS"));
                Save(store, "icon_m.png", MarkerArt.Icon(IconM, IconM, "I"));
                Save(store, "icon_s.png", MarkerArt.Icon(IconS, IconS, "I"));
                using (var s = store.CreateFile(Dir + ArtVersion)) { }
                return string.Format(CultureInfo.InvariantCulture, "art generated in {0:F0} ms", clock.Elapsed.TotalMilliseconds - t);
            }
        }

        void ShowPreview()
        {
            try
            {
                PreviewFront.Source = Load("flip_front_m.png");
                PreviewBack.Source = Load("flip_back_m.png");
                PreviewCycle.Source = Load("cycle_1.png");
                PreviewIcon.Source = Load("icon_m.png");
            }
            catch (Exception ex) { Report("preview", "EXCEPTION " + ex.Message); }
        }

        static BitmapImage Load(string name)
        {
            var bmp = new BitmapImage();
            using (var store = IsolatedStorageFile.GetUserStoreForApplication())
            using (var s = store.OpenFile(Dir + name, FileMode.Open, FileAccess.Read)) bmp.SetSource(s);
            return bmp;
        }

        // ---- tiles -------------------------------------------------------------------

        static Uri TileUri(string kind) { return new Uri("/MainPage.xaml?tile=" + kind, UriKind.Relative); }

        static ShellTile Find(string kind)
        {
            var uri = TileUri(kind).ToString();
            return ShellTile.ActiveTiles.FirstOrDefault(t => t.NavigationUri.ToString() == uri);
        }

        // Persisted, so consecutive launches alternate the content (a fresh process would repeat the same update).
        static int Next(string key, int modulo)
        {
            var settings = IsolatedStorageSettings.ApplicationSettings;
            int v;
            if (!settings.TryGetValue(key, out v)) v = 0;
            v = v % modulo + 1;
            settings[key] = v;
            settings.Save();
            return v;
        }

        static FlipTileData FlipData(bool v2)
        {
            var v = v2 ? "2" : "";
            return new FlipTileData
            {
                Title = "", BackTitle = "", BackContent = "", WideBackContent = "", Count = 0,
                SmallBackgroundImage = Iso("flip_front" + v + "_s.png"),
                BackgroundImage = Iso("flip_front" + v + "_m.png"),
                BackBackgroundImage = Iso("flip_back" + v + "_m.png"),
                WideBackgroundImage = Iso("flip_front" + v + "_w.png"),
                WideBackBackgroundImage = Iso("flip_back" + v + "_w.png"),
            };
        }

        static CycleTileData CycleData(bool reversed)
        {
            var order = Enumerable.Range(1, 9);
            if (reversed) order = order.Reverse();
            return new CycleTileData
            {
                Title = "", Count = 0,
                SmallBackgroundImage = Iso("cycle_s.png"),
                CycleImages = order.Select(i => Iso("cycle_" + i + ".png")).ToList(),
            };
        }

        static IconicTileData IconicData(int count)
        {
            return new IconicTileData
            {
                Title = "ICONIC", Count = count,
                IconImage = Iso("icon_m.png"), SmallIconImage = Iso("icon_s.png"),
                WideContent1 = "wide line one " + count, WideContent2 = "wide line two", WideContent3 = "wide line three",
            };
        }

        string Pin(string kind, ShellTileData data, bool wide)
        {
            if (Find(kind) != null) return "already pinned " + kind;
            Log("create", kind);
            probe.Save();
            ShellTile.Create(TileUri(kind), data, wide);
            Log("create_returned", kind);
            return "created " + kind;
        }

        string UnpinAll()
        {
            var n = 0;
            foreach (var t in ShellTile.ActiveTiles.ToList())
            {
                if (t.NavigationUri.ToString() == "/") continue;  // the primary tile cannot be deleted
                t.Delete(); n++;
            }
            return "deleted " + n;
        }

        string UpdateFlip()
        {
            var t = Find("flip");
            if (t == null) return "flip not pinned";
            var v2 = Next("flip_version", 2) == 1;
            Log("update", "flip v" + (v2 ? "2" : "1"));
            t.Update(FlipData(v2));
            return "flip now v" + (v2 ? "2" : "1");
        }

        string UpdateCycle()
        {
            var t = Find("cycle");
            if (t == null) return "cycle not pinned";
            var reversed = Next("cycle_version", 2) == 1;
            Log("update", "cycle " + (reversed ? "reversed" : "forward"));
            t.Update(CycleData(reversed));
            return "cycle now " + (reversed ? "9..1" : "1..9");
        }

        string UpdateIconic()
        {
            var t = Find("iconic");
            if (t == null) return "iconic not pinned";
            var iconicCount = Next("iconic_count", 99);
            Log("update", "iconic count " + iconicCount);
            t.Update(IconicData(iconicCount));
            return "iconic count " + iconicCount;
        }

        string CountPrimary()
        {
            var t = ShellTile.ActiveTiles.First();
            var primaryCount = Next("primary_count", 99);
            Log("update", "primary count " + primaryCount);
            t.Update(new FlipTileData { Count = primaryCount });
            return "primary count " + primaryCount + " (" + t.NavigationUri + ")";
        }
    }
}
