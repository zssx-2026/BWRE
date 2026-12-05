// Cli.cs — thin command line front end for the Bwre library.
// Reads a scene + event log, writes the canonical BWRE/1 text on stdout.
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using Bwre;

namespace BwreCli
{
    public static class Program
    {
        private static void Usage()
        {
            Console.Error.WriteLine("usage: BwreCli --scene <file> [--events <file>] [--lang <id>] [--out <file>]");
            Console.Error.WriteLine("       BwreCli --self-test");
        }

        public static int Main(string[] args)
        {
            string scenePath = null, eventsPath = null, outPath = null;
            string lang = "csharp";
            bool selfTest = false;
            for (int i = 0; i < args.Length; i++)
            {
                string a = args[i];
                if (a == "--scene" && i + 1 < args.Length) scenePath = args[++i];
                else if (a == "--events" && i + 1 < args.Length) eventsPath = args[++i];
                else if (a == "--lang" && i + 1 < args.Length) lang = args[++i];
                else if (a == "--out" && i + 1 < args.Length) outPath = args[++i];
                else if (a == "--self-test") selfTest = true;
                else if (a == "--help" || a == "-h") { Usage(); return 0; }
                else { Console.Error.WriteLine("unknown argument: " + a); return 2; }
            }
            if (selfTest) return SelfTest();
            if (scenePath == null) { Usage(); return 2; }

            try
            {
                Scene sc = Engine.ParseScene(Engine.ReadFile(scenePath));
                List<Event> events = eventsPath != null
                    ? Engine.ParseEvents(Engine.ReadFile(eventsPath))
                    : new List<Event>();
                string text = Engine.Emit(sc, events, lang);
                if (outPath != null)
                {
                    File.WriteAllText(outPath, text, new UTF8Encoding(false));
                }
                else
                {
                    // raw bytes: Console.Out would translate \n to \r\n on Windows
                    byte[] bytes = new UTF8Encoding(false).GetBytes(text);
                    using (Stream s = Console.OpenStandardOutput())
                    {
                        s.Write(bytes, 0, bytes.Length);
                        s.Flush();
                    }
                }
                return 0;
            }
            catch (IOException ex)
            {
                Console.Error.WriteLine("io error: " + ex.Message);
                return 1;
            }
        }

        private static int Fail(string msg)
        {
            Console.Error.WriteLine("self-test failed: " + msg);
            return 1;
        }

        private static int SelfTest()
        {
            if (Engine.Permille("0.72") != 720) return Fail("permille 0.72");
            if (Engine.Permille("1") != 1000) return Fail("permille 1");
            if (Engine.Permille(".125") != 125) return Fail("permille .125");
            if (Engine.Permille("0.5") != 500) return Fail("permille 0.5");
            if (Engine.FDiv(7, 2) != 3) return Fail("fdiv 7/2");
            if (Engine.FDiv(-7, 2) != -4) return Fail("fdiv -7/2");
            if (Engine.Clamp(5, 1, 3) != 3) return Fail("clamp");

            Scene sc = Engine.ParseScene(
                "scene main 900 600 1 normal 1 \"Self Test\"\n" +
                "theme titleH=40 tabH=32 panelH=28 statusH=24 splitW=6 btnW=46\n" +
                "dock 0 h 0.72\n" +
                "dock 1 panel editor\n" +
                "dock 1 panel out\n" +
                "tabs 0 \"main.cs\"\n" +
                "active 0\n" +
                "hit 100 80\n");
            Layout L = Engine.Build(sc, null);
            if (L.Splits.Count != 1) return Fail("split count");
            if (L.Splits[0].Ratio != 720) return Fail("split ratio");
            int a = L.Splits[0].Box.W - 6;
            int left = L.Splits[0].SRect.X;
            if (left != Engine.FDiv(a * 720 + 500, 1000)) return Fail("split width");
            string tok = Engine.HitTest(sc, L, 100, 80, "normal", 0);
            if (tok != "panelheader.editor") return Fail("hit " + tok);
            string text = Engine.Emit(sc, new List<Event>(), "csharp");
            if (!text.StartsWith("BWRE/1 csharp\n")) return Fail("emit header");
            if (!text.EndsWith("\nEND\n")) return Fail("emit end");
            Console.Out.Write("self-test ok\n");
            return 0;
        }
    }
}
