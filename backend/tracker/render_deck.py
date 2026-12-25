"""Short-lived upload renderer. Only rendered images go into the preview."""
import base64
import json
import sys

import pymupdf


def render(document):
    with pymupdf.open(stream=document, filetype="pdf") as pdf:
        if pdf.needs_pass or pdf.is_repaired or not 1 <= len(pdf) <= 50:
            raise ValueError()
        pages = []
        total = 0
        for page in pdf:
            scale = 1440 / max(page.rect.width, page.rect.height)
            pix = page.get_pixmap(matrix=pymupdf.Matrix(scale, scale), alpha=False)
            image = pix.tobytes("jpeg", jpg_quality=85)
            total += len(image)
            if total > 16 * 1024 * 1024:
                raise ValueError()
            pages.append(base64.b64encode(image).decode("ascii"))
        return pages


if __name__ == "__main__":
    try:
        json.dump(render(sys.stdin.buffer.read()), sys.stdout)
    except Exception:
        sys.exit(1)
