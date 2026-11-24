// cty puts the values of a set in buckets by the CRC-32 of their hash
// bytes, and the order of the buckets decides the order of iteration.

/// The CRC-32 checksum of the bytes with the IEEE polynomial.
func crc32IEEE(_ bytes: some Sequence<UInt8>) -> UInt32 {
  var crc: UInt32 = ~0
  for byte in bytes {
    crc = ieeeTable[Int(UInt8(truncatingIfNeeded: crc) ^ byte)] ^ (crc >> 8)
  }
  return ~crc
}

private let ieeeTable: [UInt32] = (0..<256).map { index in
  var crc = UInt32(index)
  for _ in 0..<8 {
    crc = crc & 1 == 1 ? (crc >> 1) ^ 0xEDB8_8320 : crc >> 1
  }
  return crc
}
