import { finish, inSlices } from '../clouds/preparation.js'

const cached = new WeakMap()

// Only the read-only, baked fields are cached. A caller can still build
// fresh levels for mutable bytes with volumeLevels().
export function rememberLevels(levels) {
  cached.set(levels[0].data, levels)
}

export async function ensureLevels(data, width) {
  if (!cached.has(data)) {
    const levels = await inSlices(levelRows({ data, width, height: width, depth: width }))
    rememberLevels(levels)
  }
}

// The r185 automatic mipmap pass uses 2D render attachments. The static
// noise field already exists in memory, so build the smaller RG8/RGBA8 levels
// during preparation. There is no GPU readback or per-frame conversion.
export function volumeLevels(base) {
  return finish(levelRows(base))
}

export function* levelRows(base) {
  const levels = [base]
  let { width, data } = base
  const c = data?.length / width ** 3
  if (!Number.isInteger(width) || width < 1 || base.height !== width || base.depth !== width ||
    !(data instanceof Uint8Array) || (c !== 2 && c !== 4)) {
    throw new TypeError('Expected a cubic RG8 or RGBA8 noise field')
  }
  while (width > 1) {
    const n = Math.floor(width / 2)
    const row = c * width, plane = width * row
    const bytes = new Uint8Array(c * n ** 3)
    let k = 0
    for (let z = 0; z < n; z++) for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) {
      if (x === 0 && (y & 7) === 0) yield
      for (let channel = 0; channel < c; channel++) {
        if (width === 3) {
          // The layer fields end in 3x3x3. Include all sides.
          let sum = 0
          for (let i = channel; i < data.length; i += c) sum += data[i]
          bytes[k++] = Math.round(sum / 27)
          continue
        }
        const i = 2 * (plane * z + row * y + x * c) + channel, j = i + plane
        const sum = data[i] + data[i + c] + data[i + row] + data[i + row + c] +
          data[j] + data[j + c] + data[j + row] + data[j + row + c]
        bytes[k++] = (sum + 4) >> 3
      }
    }
    levels.push({ data: bytes, width: n, height: n, depth: n })
    width = n
    data = bytes
  }
  return levels
}

function installLevels(volume, upload) {
  if (!volume.generateMipmaps) return
  const levels = cached.get(volume.image.data) ?? volumeLevels(volume.image)
  volume.mipmaps = levels.slice()
  volume.generateMipmaps = false
  volume.unpackAlignment = 1
  const previous = volume.onUpdate
  volume.onUpdate = function (texture) {
    upload(texture.mipmaps)
    if (previous) previous.call(this, texture)
  }
}

// Install before the first upload. Three binds the 3D texture and sets
// unpackAlignment before calling onUpdate, including after context restore.
// The hook changes no pixel-store flags, texture units or bindings.
export function prepareVolumeGL(renderer, volume) {
  installLevels(volume, levels => {
    const gl = renderer.getContext()
    for (let level = 1; level < levels.length; level++) {
      const { width, data } = levels[level]
      gl.texSubImage3D(gl.TEXTURE_3D, level, 0, 0, 0,
        width, width, width, data.length === 4 * width ** 3 ? gl.RGBA : gl.RG, gl.UNSIGNED_BYTE, data)
    }
  })
}

export function prepareVolume(renderer, volume) {
  // Three uploads the base slices itself. Write the remaining levels into
  // the same GPU texture, preserving native trilinear filtering and wrapping.
  installLevels(volume, levels => {
    const { backend } = renderer
    const { texture } = backend.get(volume)
    for (let level = 1; level < levels.length; level++) {
      const { width, data } = levels[level]
      backend.device.queue.writeTexture({ texture, mipLevel: level }, data,
        { bytesPerRow: data.length / (width * width), rowsPerImage: width }, [width, width, width])
    }
  })
}
