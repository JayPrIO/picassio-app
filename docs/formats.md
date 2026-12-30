# Formats

| | |
|---|---|
| **Opens** | JPEG, PNG, HEIC, AVIF, TIFF, WebP, JPEG XL, GIF (first frame), PSD, BMP and others, plus RAW files such as ARW, CR2, CR3, NEF, RAF, ORF, RW2 and DNG |
| **Saves in place** | JPEG, PNG, HEIC, AVIF, TIFF |
| **Exports** | JPEG, PNG, HEIC, AVIF, TIFF |

RAW support depends on the camera models macOS knows. For other models, Picassio shows the preview stored in the file, if there is one, and uses it for saving and exporting too. That preview can be smaller than the full photo.

macOS can read WebP and JPEG XL but can't write them, so Picassio can't export to those.

Picassio doesn't open pictures with more than 1 billion pixels, because a small damaged or malicious file can claim to be that big and use up all memory.
