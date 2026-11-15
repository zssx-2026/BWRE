package bwre;

import java.io.IOException;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;

/**
 * Thin CLI over the library (SPEC §1):
 *
 *   java -cp hub/java/bwre.jar bwre.Main --scene s.scene [--events e.events] [--lang java]
 *   java -cp hub/java/bwre.jar bwre.Main --self-test
 *   java -cp hub/java/bwre.jar bwre.Main --scene s.scene --gui      (undecorated Swing window)
 */
public final class Main {
    /** Embedded scene used by --self-test so the check needs no input files. */
    static final String SELF_SCENE = """
            scene editor 1280 800 1.0 normal 1 "BWRE - Untitled-1.bwre"
            theme bg=#1b1b1b chrome=#2b2b2b border=#0e0e0e text=#d6d6d6 accent=#2d7ff9 panel=#232323 panelHeader=#2f2f2f tabActive=#3a3a3a tabIdle=#262626 btnHover=#3f3f3f radius=8 titleH=40 tabH=32 panelH=28 statusH=24 splitW=6 btnW=46
            dock 0 h 0.72
            dock 1 panel documents
            dock 1 v 0.58
            dock 2 panel layers
            dock 2 panel history
            tabs 2 "Untitled-1.bwre" "poster-final.bwre"
            active 0
            menu 0 0
            hits 4
            hit 4 4
            hit 640 20
            hit 1210 20
            hit 930 300
            """;

    private Main() {}

    public static void main(String[] argv) throws IOException {
        String scenePath = null, eventsPath = null, lang = "java";
        boolean selfTest = false, gui = false;
        for (int i = 0; i < argv.length; i++) {
            switch (argv[i]) {
                case "--scene" -> scenePath = argv[++i];
                case "--events" -> eventsPath = argv[++i];
                case "--lang" -> lang = argv[++i];
                case "--self-test" -> selfTest = true;
                case "--gui" -> gui = true;
                default -> { /* ignore unknown flags */ }
            }
        }
        if (scenePath == null && !selfTest && !gui) {
            System.err.println("usage: bwre.Main --scene <path.scene> [--events <path.events>] [--lang <id>]");
            System.err.println("       bwre.Main --self-test | --scene <path.scene> --gui");
            System.exit(2);
        }
        String sceneText = scenePath != null
                ? Files.readString(Path.of(scenePath), StandardCharsets.UTF_8)
                : SELF_SCENE;
        Scene sc = Scene.parse(sceneText);
        List<Engine.Event> events = eventsPath != null
                ? Engine.parseEvents(Files.readString(Path.of(eventsPath), StandardCharsets.UTF_8))
                : List.of();

        if (gui) {
            SwingDemo.open(sc);
            return;
        }
        if (selfTest && scenePath == null) {
            int n = SelfTest.run(sc, events);
            System.err.println("self-test: " + n + " checks passed");
        }
        PrintStream out = new PrintStream(System.out, false, StandardCharsets.UTF_8);
        out.print(Engine.canonical(sc, events, lang));
        out.flush();
    }
}
