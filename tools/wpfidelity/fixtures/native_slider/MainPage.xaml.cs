using System;
using System.Globalization;
using System.IO;
using System.IO.IsolatedStorage;
using System.Text;
using System.Windows;
using System.Windows.Input;
using Microsoft.Phone.Controls;

namespace SliderReference
{
    public partial class MainPage : PhoneApplicationPage
    {
        private readonly System.Diagnostics.Stopwatch clock = System.Diagnostics.Stopwatch.StartNew();
        private readonly StringBuilder states = new StringBuilder("t_ms,id,value\n");
        private readonly StringBuilder inputs = new StringBuilder("t_ms,event,id,x,y\n");
        private readonly WpFidelity.FidelityProbe probe;

        public MainPage()
        {
            InitializeComponent();
            Loaded += (sender, args) => Touch.FrameReported += RecordTouch;
            Unloaded += (sender, args) => Touch.FrameReported -= RecordTouch;
            probe = WpFidelity.FidelityProbe.Attach(this, "ValueSlider", "DisabledSlider");
            App.SaveEvidence = () => { Save(); probe.Save(); };
            // Subscribed here, not in XAML: Value="35" raises ValueChanged inside InitializeComponent.
            ValueSlider.ValueChanged += SliderValueChanged;
        }

        private void SliderValueChanged(object sender, RoutedPropertyChangedEventArgs<double> args)
        {
            var name = ((FrameworkElement)sender).Name;
            states.AppendFormat(CultureInfo.InvariantCulture, "{0:F4},{1},{2:R}\n", clock.Elapsed.TotalMilliseconds, name, args.NewValue);
            probe.Mark("value", name + "=" + args.NewValue.ToString("R", CultureInfo.InvariantCulture));
        }

        private void RecordTouch(object sender, TouchFrameEventArgs args)
        {
            foreach (var point in args.GetTouchPoints(this))
                inputs.AppendFormat(CultureInfo.InvariantCulture, "{0:F4},{1},{2},{3:F4},{4:F4}\n", clock.Elapsed.TotalMilliseconds, point.Action, point.TouchDevice.Id, point.Position.X, point.Position.Y);
        }

        private void Save()
        {
            using (var store = IsolatedStorageFile.GetUserStoreForApplication())
            {
                using (var writer = new StreamWriter(store.CreateFile("state.csv"))) writer.Write(states.ToString());
                using (var writer = new StreamWriter(store.CreateFile("inputs.csv"))) writer.Write(inputs.ToString());
                using (var writer = new StreamWriter(store.CreateFile("platform.txt")))
                {
                    writer.WriteLine("os=" + Environment.OSVersion);
                    writer.WriteLine("control=" + typeof(System.Windows.Controls.Slider).Assembly.FullName);
                    writer.WriteLine("viewport=" + ActualWidth + "x" + ActualHeight);
                    writer.WriteLine("clock_frequency=" + System.Diagnostics.Stopwatch.Frequency);
                    writer.WriteLine("input_logging_enabled=True");
                }
            }
        }
    }
}
