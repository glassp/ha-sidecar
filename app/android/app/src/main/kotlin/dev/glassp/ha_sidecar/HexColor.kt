package dev.glassp.ha_sidecar

/** Color settings are stored as `#RRGGBB`. Pure Kotlin (no Android classes) so it is unit-tested on the JVM. */
object HexColor {
    private val HEX = Regex("[0-9a-fA-F]{3}|[0-9a-fA-F]{6}")

    /** Accepts `#RRGGBB`, `RRGGBB`, `#RGB` and `RGB`; null if it is none of these. */
    fun normalize(raw: String): String? {
        val s = raw.trim().removePrefix("#")
        if (!HEX.matches(s)) return null
        val full = if (s.length == 3) s.map { "$it$it" }.joinToString("") else s
        return "#" + full.uppercase()
    }
}
