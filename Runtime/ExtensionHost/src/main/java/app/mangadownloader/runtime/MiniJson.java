package app.mangadownloader.runtime;

import java.util.LinkedHashMap;
import java.util.Map;

/** Deliberately small flat-object JSON parser for the host command envelope. */
final class MiniJson {
    private MiniJson() {}

    static Map<String, String> parseObject(String input) {
        Map<String, String> result = new LinkedHashMap<String, String>();
        int[] index = new int[] {0};
        skip(input, index);
        expect(input, index, '{');
        skip(input, index);
        if (peek(input, index) == '}') return resultAfterEmpty(input, index, result);
        while (true) {
            String key = string(input, index);
            skip(input, index);
            expect(input, index, ':');
            skip(input, index);
            String value = string(input, index);
            result.put(key, value);
            skip(input, index);
            char next = peek(input, index);
            if (next == '}') { index[0]++; break; }
            expect(input, index, ',');
            skip(input, index);
        }
        skip(input, index);
        if (index[0] != input.length()) throw new IllegalArgumentException("Unexpected trailing JSON data");
        return result;
    }

    private static Map<String, String> resultAfterEmpty(String input, int[] index, Map<String, String> result) {
        index[0]++;
        skip(input, index);
        if (index[0] != input.length()) throw new IllegalArgumentException("Unexpected trailing JSON data");
        return result;
    }

    static String quote(String value) {
        StringBuilder out = new StringBuilder("\"");
        for (int i = 0; i < value.length(); i++) {
            char c = value.charAt(i);
            if (c == '"' || c == '\\') out.append('\\').append(c);
            else if (c == '\n') out.append("\\n");
            else if (c == '\r') out.append("\\r");
            else if (c == '\t') out.append("\\t");
            else if (c < 0x20) out.append(String.format("\\u%04x", (int)c));
            else out.append(c);
        }
        return out.append('"').toString();
    }

    private static String string(String input, int[] index) {
        expect(input, index, '"');
        StringBuilder out = new StringBuilder();
        while (index[0] < input.length()) {
            char c = input.charAt(index[0]++);
            if (c == '"') return out.toString();
            if (c == '\\') {
                if (index[0] >= input.length()) break;
                char escaped = input.charAt(index[0]++);
                if (escaped == '"' || escaped == '\\' || escaped == '/') out.append(escaped);
                else if (escaped == 'n') out.append('\n');
                else if (escaped == 'r') out.append('\r');
                else if (escaped == 't') out.append('\t');
                else if (escaped == 'b') out.append('\b');
                else if (escaped == 'f') out.append('\f');
                else if (escaped == 'u') {
                    if (index[0] + 4 > input.length()) throw new IllegalArgumentException("Invalid JSON unicode escape");
                    out.append((char)Integer.parseInt(input.substring(index[0], index[0] + 4), 16));
                    index[0] += 4;
                } else throw new IllegalArgumentException("Invalid JSON escape");
            } else {
                if (c < 0x20) throw new IllegalArgumentException("Invalid control character in JSON string");
                out.append(c);
            }
        }
        throw new IllegalArgumentException("Unterminated JSON string");
    }

    private static void skip(String input, int[] index) {
        while (index[0] < input.length() && Character.isWhitespace(input.charAt(index[0]))) index[0]++;
    }
    private static char peek(String input, int[] index) {
        if (index[0] >= input.length()) throw new IllegalArgumentException("Unexpected end of JSON");
        return input.charAt(index[0]);
    }
    private static void expect(String input, int[] index, char expected) {
        if (peek(input, index) != expected) throw new IllegalArgumentException("Expected '" + expected + "' in JSON");
        index[0]++;
    }
}