package dev.juanchi.lab.springboot;

public record QueryWindow(int limit, int offset) {
  private static final int DEFAULT_LIMIT = 100;
  private static final int MAX_LIMIT = 500;

  public static QueryWindow of(Integer limit, Integer offset) {
    var effectiveLimit = limit == null ? DEFAULT_LIMIT : limit;
    var effectiveOffset = offset == null ? 0 : offset;

    if (effectiveLimit < 1 || effectiveLimit > MAX_LIMIT) {
      throw new IllegalArgumentException("limit must be between 1 and 500");
    }
    if (effectiveOffset < 0) {
      throw new IllegalArgumentException("offset must be greater than or equal to 0");
    }

    return new QueryWindow(effectiveLimit, effectiveOffset);
  }
}
