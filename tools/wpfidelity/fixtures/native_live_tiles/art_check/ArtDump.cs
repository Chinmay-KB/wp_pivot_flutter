// Host tool: writes every PNG of MarkerArt.All() to a directory, for art_check.py.
// Not part of the fixture app; art_check.py compiles it with MarkerArt.cs.
using System;
using System.IO;
using LiveTilesReference;

static class ArtDump
{
    static int Main(string[] args)
    {
        if (args.Length != 1) { Console.Error.WriteLine("usage: ArtDump <outdir>"); return 2; }
        Directory.CreateDirectory(args[0]);
        var n = 0;
        foreach (var entry in MarkerArt.All())
        {
            File.WriteAllBytes(Path.Combine(args[0], entry.Key), MarkerArt.Png(entry.Value));
            n++;
        }
        Console.WriteLine(n + " files");
        return 0;
    }
}
