package com.nutritrack.shared;

import java.text.Normalizer;
import java.util.Locale;
import java.util.regex.Pattern;

/**
 * Pure Java normaliser mirroring mobile `core/utils/normaliser.dart`.
 * Used strictly for comparison/indexing; original raw spellings are preserved.
 */
public final class TextNormaliser {

    private static final Pattern ZERO_WIDTH = Pattern.compile("[\\u200B-\\u200D\\uFEFF]+");
    private static final Pattern NON_ALNUM = Pattern.compile("[^a-z0-9\\s]");
    private static final Pattern MULTI_SPACE = Pattern.compile("\\s+");
    private static final Pattern AWC_PREFIX = Pattern.compile("^(?:awc|anganwadi|centre|center)\\b\\s*");
    private static final Pattern NO_TOKEN = Pattern.compile("\\bno\\.?\\s*");

    private TextNormaliser() {}

    public static String normaliseName(String raw) {
        if (raw == null || raw.isBlank()) return "";
        String s = ZERO_WIDTH.matcher(raw).replaceAll(" ");
        s = Normalizer.normalize(s, Normalizer.Form.NFKC).toLowerCase(Locale.ROOT);
        s = NON_ALNUM.matcher(s).replaceAll(" ");
        return MULTI_SPACE.matcher(s).replaceAll(" ").trim();
    }

    public static String normaliseAwc(String raw) {
        String s = normaliseName(raw);
        s = AWC_PREFIX.matcher(s).replaceAll("");
        s = NO_TOKEN.matcher(s).replaceAll("");
        return MULTI_SPACE.matcher(s).replaceAll(" ").trim();
    }

    public static String normaliseContact(String raw) {
        if (raw == null || raw.isBlank()) return "";
        return raw.replaceAll("[^0-9]", "");
    }
}
