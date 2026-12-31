package com.nutritrack.shared;

import java.util.Set;

/**
 * Exact 3x3 nutritional transition engine matching mobile `transition_engine.dart`.
 * Never coerces missing/NOT_ASSESSED states into NORMAL.
 */
public final class TransitionEngine {

    private static final Set<String> COMPARABLE = Set.of("SAM", "MAM", "NORMAL");

    private TransitionEngine() {}

    public record TransitionResult(String code, String category) {}

    public static TransitionResult compute(String previous, String current) {
        if (previous == null || current == null
                || !COMPARABLE.contains(previous) || !COMPARABLE.contains(current)) {
            return new TransitionResult("NON_COMPARABLE", "NON_COMPARABLE");
        }
        String code = previous + "_TO_" + current;
        int prevRank = rank(previous);
        int currRank = rank(current);
        String category;
        if (currRank > prevRank) {
            category = "IMPROVED";
        } else if (currRank < prevRank) {
            category = "DETERIORATED";
        } else {
            category = "UNCHANGED";
        }
        return new TransitionResult(code, category);
    }

    private static int rank(String classification) {
        return switch (classification) {
            case "SAM" -> 0;
            case "MAM" -> 1;
            case "NORMAL" -> 2;
            default -> -1;
        };
    }
}
