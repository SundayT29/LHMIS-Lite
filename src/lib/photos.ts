/**
 * Photos are taken with the camera and made small on the phone, the same
 * size and quality the website stores (longest side 1000 pixels, JPEG), so
 * they are quick to send over mobile data. The server shrinks them again
 * like any upload and makes the thumbnail.
 */
import { Directory, File, Paths } from 'expo-file-system'
import { ImageManipulator, SaveFormat } from 'expo-image-manipulator'
import * as ImagePicker from 'expo-image-picker'
import * as Crypto from 'expo-crypto'

const MAX_SIDE = 1000
const QUALITY = 0.8

function photoFolder(): Directory {
  const folder = new Directory(Paths.document, 'photos')
  if (!folder.exists) folder.create()
  return folder
}

export class CameraPermissionError extends Error {
  constructor() {
    super('LHMIS needs the camera to take photos. Allow it in the phone settings.')
  }
}

/** Take a photo and keep a small copy. Returns its file, or null if the person cancelled. */
export async function takePhoto(): Promise<string | null> {
  const permission = await ImagePicker.requestCameraPermissionsAsync()
  if (!permission.granted) throw new CameraPermissionError()
  const result = await ImagePicker.launchCameraAsync({ mediaTypes: ['images'], quality: 0.9 })
  if (result.canceled || !result.assets[0]) return null
  const original = result.assets[0]

  let { width, height } = original
  if (!width || !height) {
    const probe = await ImageManipulator.manipulate(original.uri).renderAsync()
    ;({ width, height } = probe)
  }
  const context = ImageManipulator.manipulate(original.uri)
  if (Math.max(width, height) > MAX_SIDE) {
    context.resize(width >= height ? { width: MAX_SIDE } : { height: MAX_SIDE })
  }
  const image = await context.renderAsync()
  const saved = await image.saveAsync({ format: SaveFormat.JPEG, compress: QUALITY })

  const kept = new File(photoFolder(), `${Crypto.randomUUID()}.jpg`)
  await new File(saved.uri).move(kept)
  deletePhoto(original.uri) // the camera's full-size copy
  return kept.uri
}

export function deletePhoto(uri: string): void {
  try {
    const file = new File(uri)
    if (file.exists) file.delete()
  } catch {
    // Already gone.
  }
}

export function deleteAllPhotos(): void {
  try {
    const folder = new Directory(Paths.document, 'photos')
    if (folder.exists) folder.delete()
  } catch {
    // Nothing to remove.
  }
}
