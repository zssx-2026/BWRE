package bwre;

import java.util.ArrayList;
import java.util.List;

/** Line tokenizer for .scene / .events (SPEC §2): whitespace separated, "..." quoted, \" is a literal quote. */
public final class Tokenizer {
    private Tokenizer() {}

    public static List<String> tokenize(String line) {
        List<String> out = new ArrayList<>();
        int i = 0, n = line.length();
        while (i < n) {
            while (i < n && isSpace(line.charAt(i))) i++;
            if (i >= n) break;
            if (line.charAt(i) == '"') {
                i++;
                StringBuilder sb = new StringBuilder();
                while (i < n && line.charAt(i) != '"') {
                    if (line.charAt(i) == '\\' && i + 1 < n) i++; // backslash escapes the next char
                    sb.append(line.charAt(i++));
                }
                i++;
                out.add(sb.toString());
            } else {
                int start = i;
                while (i < n && !isSpace(line.charAt(i))) i++;
                out.add(line.substring(start, i));
            }
        }
        return out;
    }

    private static boolean isSpace(char c) {
        return Character.isWhitespace(c);
    }
}
