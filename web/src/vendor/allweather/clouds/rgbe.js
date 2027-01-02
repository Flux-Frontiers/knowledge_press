function validateDimension(value, name) {
  if (!Number.isSafeInteger(value) || value <= 0) {
    throw new RangeError(`${name} must be a positive safe integer`)
  }
}

function encodePixel(row, pixel, red, green, blue) {
  const maximum = Math.max(red, green, blue)
  const offset = pixel * 4
  if (maximum === 0) {
    row[offset] = 0
    row[offset + 1] = 0
    row[offset + 2] = 0
    row[offset + 3] = 0
    return
  }

  let exponent = Math.floor(Math.log2(maximum)) + 1
  const upper = 2 ** exponent
  if (maximum >= upper) exponent++
  else if (maximum < upper / 2) exponent--

  // RGBE has a biased exponent from 1 through 255. Values outside that
  // range are quantized at the nearest representable end of the range.
  exponent = Math.max(-127, Math.min(127, exponent))
  const scale = 2 ** (8 - exponent)
  row[offset] = Math.min(255, Math.floor(red * scale))
  row[offset + 1] = Math.min(255, Math.floor(green * scale))
  row[offset + 2] = Math.min(255, Math.floor(blue * scale))
  row[offset + 3] = exponent + 128
}

function repeatedLength(row, channel, start, width) {
  const value = row[start * 4 + channel]
  let end = start + 1
  const limit = Math.min(width, start + 127)
  while (end < limit && row[end * 4 + channel] === value) end++
  return end - start
}

function encodeChannel(row, channel, width, output, outputOffset) {
  let position = 0
  while (position < width) {
    const runLength = repeatedLength(row, channel, position, width)
    if (runLength >= 4) {
      output[outputOffset++] = 128 + runLength
      output[outputOffset++] = row[position * 4 + channel]
      position += runLength
      continue
    }

    const literalStart = position
    position += runLength
    while (position < width && position - literalStart < 128) {
      const nextRun = repeatedLength(row, channel, position, width)
      if (nextRun >= 4) break
      const count = Math.min(nextRun, 128 - (position - literalStart))
      position += count
      if (count < nextRun) break
    }

    const literalLength = position - literalStart
    output[outputOffset++] = literalLength
    for (let i = literalStart; i < position; i++) {
      output[outputOffset++] = row[i * 4 + channel]
    }
  }
  return outputOffset
}

function encodeScanline(rgb, width, stride, offset) {
  const pixels = new Uint8Array(width * 4)
  for (let pixel = 0; pixel < width; pixel++) {
    const inputOffset = offset + pixel * stride
    encodePixel(pixels, pixel,
      Math.max(0, rgb[inputOffset]),
      Math.max(0, rgb[inputOffset + 1]),
      Math.max(0, rgb[inputOffset + 2]))
  }

  if (width < 8 || width > 0x7fff) return pixels

  const capacity = 4 + 4 * (width + Math.ceil(width / 128))
  const encoded = new Uint8Array(capacity)
  encoded[0] = 2
  encoded[1] = 2
  encoded[2] = width >> 8
  encoded[3] = width & 0xff

  let outputOffset = 4
  for (let channel = 0; channel < 4; channel++) {
    outputOffset = encodeChannel(pixels, channel, width, encoded, outputOffset)
  }
  return outputOffset === encoded.length ? encoded : encoded.slice(0, outputOffset)
}

/**
 * Creates a row writer for a linear RGB Radiance HDR image.
 *
 * Rows are supplied from top to bottom as Float32Array data. Negative
 * components are clamped to zero. Non-finite components are rejected.
 */
export function createRadianceWriter(width, height) {
  validateDimension(width, 'width')
  validateDimension(height, 'height')
  if (!Number.isSafeInteger(width * 4)) {
    throw new RangeError('width is too large')
  }

  const headerText = `#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y ${height} +X ${width}\n`
  const header = new TextEncoder().encode(headerText)
  const rows = []
  let rowCount = 0
  let outputLength = header.length
  let result

  return {
    writeRow(rgb, stride = 4, offset = 0) {
      if (result) throw new TypeError('cannot write after finish()')
      if (rowCount >= height) throw new RangeError('all image rows have already been written')
      if (!(rgb instanceof Float32Array)) throw new TypeError('row must be a Float32Array')
      if (stride !== 3 && stride !== 4) throw new RangeError('stride must be 3 or 4')
      if (!Number.isSafeInteger(offset) || offset < 0) throw new RangeError('offset must be a non-negative safe integer')

      const lastComponent = offset + width * stride - 1
      if (!Number.isSafeInteger(lastComponent) || lastComponent >= rgb.length) {
        throw new RangeError('row does not contain enough RGB components')
      }

      for (let pixel = 0; pixel < width; pixel++) {
        const inputOffset = offset + pixel * stride
        if (!Number.isFinite(rgb[inputOffset]) ||
            !Number.isFinite(rgb[inputOffset + 1]) ||
            !Number.isFinite(rgb[inputOffset + 2])) {
          throw new RangeError('row RGB components must be finite')
        }
      }

      const encoded = encodeScanline(rgb, width, stride, offset)
      rows.push(encoded)
      outputLength += encoded.length
      rowCount++
    },

    finish() {
      if (result) return result
      if (rowCount !== height) {
        throw new RangeError(`expected ${height} rows, received ${rowCount}`)
      }

      result = new Uint8Array(outputLength)
      result.set(header)
      let outputOffset = header.length
      for (const row of rows) {
        result.set(row, outputOffset)
        outputOffset += row.length
      }
      rows.length = 0
      return result
    }
  }
}
