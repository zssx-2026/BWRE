package bwre

/** Line tokenizer for .scene / .events (SPEC §2): whitespace separated, "..." quoted, backslash escapes. */
object Tokenizer {
    fun tokenize(line: String): List<String> {
        val out = ArrayList<String>()
        var i = 0
        val n = line.length
        while (i < n) {
            while (i < n && line[i].isWhitespace()) i++
            if (i >= n) break
            if (line[i] == '"') {
                i++
                val sb = StringBuilder()
                while (i < n && line[i] != '"') {
                    if (line[i] == '\\' && i + 1 < n) i++
                    sb.append(line[i++])
                }
                i++
                out.add(sb.toString())
            } else {
                val start = i
                while (i < n && !line[i].isWhitespace()) i++
                out.add(line.substring(start, i))
            }
        }
        return out
    }
}
