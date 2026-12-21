package com.sebappz.dsnes

/** [status] 0 means the request failed before any answer (network, TLS, timeout). */
class RaHttpResponse(val status: Int, val body: ByteArray)
