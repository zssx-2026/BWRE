package bwre

import java.io.IOException
import java.nio.charset.StandardCharsets
import java.nio.file.Files
import java.nio.file.Path

/**
 * Thin CLI over the library (SPEC §1):
 *
 *   java -cp hub/kotlin/bwre.jar bwre.Main --scene s.scene [--events e.events] [--lang kotlin]
 *   java -cp hub/kotlin/bwre.jar bwre.Main --self-test
 */
object Main {
    /** Embedded scene used by --self-test so the check needs no input files. */
    private val SELF_SCENE = """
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
    """.trimIndent() + "\n"

    @JvmStatic
    fun main(argv: Array<String>) {
        var scenePath: String? = null
        var eventsPath: String? = null
        var lang = "kotlin"
        var selfTest = false
        var i = 0
        while (i < argv.size) {
            when (argv[i]) {
                "--scene" -> { scenePath = argv[++i] }
                "--events" -> { eventsPath = argv[++i] }
                "--lang" -> { lang = argv[++i] }
                "--self-test" -> selfTest = true
                else -> { /* ignore unknown flags */ }
            }
            i++
        }
        if (scenePath == null && !selfTest) {
            System.err.println("usage: bwre.Main --scene <path.scene> [--events <path.events>] [--lang <id>]")
            System.err.println("       bwre.Main --self-test")
            System.exit(2)
        }
        val sceneText = if (scenePath != null) Files.readString(Path.of(scenePath), StandardCharsets.UTF_8) else SELF_SCENE
        val sc = Scene.parse(sceneText)
        val events = if (eventsPath != null)
            Engine.parseEvents(Files.readString(Path.of(eventsPath), StandardCharsets.UTF_8)) else emptyList()

        if (selfTest && scenePath == null) {
            System.err.println("self-test: " + SelfTest.run(sc) + " checks passed")
        }
        print(Engine.canonical(sc, events, lang))
        System.out.flush()
    }
}
