package dev.glassp.ha_sidecar

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class HexColorTest {
    @Test fun fullHex() = assertEquals("#A67B5B", HexColor.normalize("#A67B5B"))
    @Test fun lowerCaseWithoutHash() = assertEquals("#A67B5B", HexColor.normalize(" a67b5b "))
    @Test fun shortForm() = assertEquals("#FFAA00", HexColor.normalize("#fa0"))
    @Test fun blankIsInvalid() = assertNull(HexColor.normalize(""))
    @Test fun wrongLengthIsInvalid() = assertNull(HexColor.normalize("#A67B5"))
    @Test fun namesAreInvalid() = assertNull(HexColor.normalize("coffee"))
}
