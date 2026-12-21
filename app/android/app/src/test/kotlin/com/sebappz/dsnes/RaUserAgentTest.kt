package com.sebappz.dsnes

import org.junit.Assert.assertEquals
import org.junit.Test

class RaUserAgentTest {
    @Test
    fun joinsNameVersionSystemAndClause() {
        assertEquals(
            "Hihou/0.12.0 (Android 13) rcheevos/12.4",
            RaUserAgent.compose("0.12.0", "13", "rcheevos/12.4"),
        )
    }

    @Test
    fun keepsTheNameWhenTheVersionIsUnknown() {
        assertEquals("Hihou (Android 13) rcheevos/12.4", RaUserAgent.compose(null, "13", "rcheevos/12.4"))
    }

    @Test
    fun omitsAnUnknownSystemAndAnEmptyClause() {
        assertEquals("Hihou/0.12.0", RaUserAgent.compose("0.12.0", null, ""))
        assertEquals("Hihou/0.12.0", RaUserAgent.compose("0.12.0", "", ""))
    }

    @Test
    fun dropsLineBreaksAndNonAsciiFromTheHeader() {
        assertEquals(
            "Hihou/1.02 (Android 14) rcheevos/1",
            RaUserAgent.compose("1.0\r\n2é", "1\n4", "rcheevos/1\n"),
        )
    }
}
