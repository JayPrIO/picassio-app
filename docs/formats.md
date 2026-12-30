---
description: The photo formats Picassio opens, saves and exports, including HEIC, AVIF, WebP and camera RAW files.
---

# Formats

<div class="full-width" markdown>

| Format | Opens | Saves in place | Exports |
|---|:---:|:---:|:---:|
| **JPEG** | <span class="yes">:lucide-check:{ title="Yes" }</span> | <span class="yes">:lucide-check:{ title="Yes" }</span> | <span class="yes">:lucide-check:{ title="Yes" }</span> |
| **PNG** | <span class="yes">:lucide-check:{ title="Yes" }</span> | <span class="yes">:lucide-check:{ title="Yes" }</span> | <span class="yes">:lucide-check:{ title="Yes" }</span> |
| **HEIC** | <span class="yes">:lucide-check:{ title="Yes" }</span> | <span class="yes">:lucide-check:{ title="Yes" }</span> | <span class="yes">:lucide-check:{ title="Yes" }</span> |
| **AVIF** | <span class="yes">:lucide-check:{ title="Yes" }</span> | <span class="yes">:lucide-check:{ title="Yes" }</span> | <span class="yes">:lucide-check:{ title="Yes" }</span> |
| **TIFF** | <span class="yes">:lucide-check:{ title="Yes" }</span> | <span class="yes">:lucide-check:{ title="Yes" }</span> | <span class="yes">:lucide-check:{ title="Yes" }</span> |
| **WebP** | <span class="yes">:lucide-check:{ title="Yes" }</span> | <span class="no">:lucide-minus:{ title="No" }</span> | <span class="no">:lucide-minus:{ title="No" }</span> |
| **JPEG XL** | <span class="yes">:lucide-check:{ title="Yes" }</span> | <span class="no">:lucide-minus:{ title="No" }</span> | <span class="no">:lucide-minus:{ title="No" }</span> |
| **GIF (first frame)** | <span class="yes">:lucide-check:{ title="Yes" }</span> | <span class="no">:lucide-minus:{ title="No" }</span> | <span class="no">:lucide-minus:{ title="No" }</span> |
| **PSD** | <span class="yes">:lucide-check:{ title="Yes" }</span> | <span class="no">:lucide-minus:{ title="No" }</span> | <span class="no">:lucide-minus:{ title="No" }</span> |
| **BMP and others** | <span class="yes">:lucide-check:{ title="Yes" }</span> | <span class="no">:lucide-minus:{ title="No" }</span> | <span class="no">:lucide-minus:{ title="No" }</span> |
| **RAW** | <span class="yes">:lucide-check:{ title="Yes" }</span> | <span class="no">:lucide-minus:{ title="No" }</span> | <span class="no">:lucide-minus:{ title="No" }</span> |

</div>

When a format can't be saved in place, Save asks for a new file and leaves the original alone. The same goes for files that hold several images.

## RAW

Picassio opens RAW files such as ARW, CR2, CR3, NEF, RAF, ORF, RW2 and DNG, as long as macOS knows the camera model.

For other models, it shows the preview stored in the file, if there is one, and uses that for saving and exporting too. The preview can be smaller than the full photo.

## WebP and JPEG XL

macOS can read these but can't write them, so Picassio can't export to them.

## Very large pictures

From version 1.0.1, Picassio doesn't open pictures with more than 1 billion pixels. A small damaged or malicious file can claim to be that big and use up all memory.
