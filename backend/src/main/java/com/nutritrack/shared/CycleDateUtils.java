package com.nutritrack.shared;

import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.Locale;

/**
 * ADR-012 helpers: Apr-Sep = VISIT_1, Oct-Mar = VISIT_2, month-only label formatter.
 */
public final class CycleDateUtils {

    private static final DateTimeFormatter MONTH_YEAR_FMT =
            DateTimeFormatter.ofPattern("MMM yyyy", Locale.ENGLISH);

    private CycleDateUtils() {}

    public static String monthLabel(LocalDate date) {
        return date.format(MONTH_YEAR_FMT);
    }

    public static String visitTypeForDate(LocalDate date) {
        int m = date.getMonthValue();
        return (m >= 4 && m <= 9) ? "VISIT_1" : "VISIT_2";
    }

    public static String cycleIdForYearAndDate(String screeningYear, LocalDate date) {
        String prefix = "cyc-" + screeningYear;
        return "VISIT_1".equals(visitTypeForDate(date)) ? prefix + "-v1" : prefix + "-v2";
    }
}
