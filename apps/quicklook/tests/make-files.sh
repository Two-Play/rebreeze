#!/bin/bash
# Makes the test files of every kind the quick preview knows into a folder:
#   apps/quicklook/tests/make-files.sh <folder>
# Pictures with ImageMagick, a PDF, a zip and a tar.gz with Python, video
# and music with ffmpeg (from the toolbox, else the host's; without it they
# are left out and the test says so), a font copied from the system's.
# Everything is small and made up: no private files.
set -eu
DIR=$1
TOOLBOX=${TOOLBOX:-rebreeze-dev}
mkdir -p "$DIR"
cd "$DIR"

# ---- pictures --------------------------------------------------------------------------
magick -size 1600x1000 gradient:'#2b5876-#4e4376' -fill '#ffffff' -draw 'circle 800,500 800,200' photo.png
magick -size 120x80 -delay 20 xc:'#e74c3c' xc:'#2ecc71' xc:'#3498db' -loop 0 anim.gif
magick -size 120x80 -delay 20 xc:'#f1c40f' xc:'#9b59b6' -loop 0 anim.webp 2>/dev/null || true
cat > drawing.svg <<'SVG'
<svg xmlns="http://www.w3.org/2000/svg" width="400" height="300" viewBox="0 0 400 300">
  <rect x="10" y="10" width="380" height="280" rx="24" fill="#3daee9"/>
  <circle cx="200" cy="150" r="90" fill="#fdbc4b"/>
  <path d="M120 230 L200 90 L280 230 Z" fill="#232629" opacity="0.6"/>
</svg>
SVG

# ---- a PDF of two pages, an archive of each kind (Python, no extra modules) ----------------
python3 -I - <<'PY'
import io, tarfile, zipfile
def pdf(path, pages):
    objs = []
    kids = " ".join(f"{3 + i * 2} 0 R" for i in range(len(pages)))
    objs.append("<< /Type /Catalog /Pages 2 0 R >>")
    objs.append(f"<< /Type /Pages /Kids [{kids}] /Count {len(pages)} >>")
    font = 3 + len(pages) * 2
    for i, text in enumerate(pages):
        objs.append(f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 420 595] /Contents {4 + i * 2} 0 R /Resources << /Font << /F1 {font} 0 R >> >> >>")
        stream = f"BT /F1 28 Tf 60 500 Td ({text}) Tj ET"
        objs.append(f"<< /Length {len(stream)} >>\nstream\n{stream}\nendstream")
    objs.append("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")
    out = io.BytesIO()
    out.write(b"%PDF-1.4\n")
    offsets = []
    for n, o in enumerate(objs, 1):
        offsets.append(out.tell())
        out.write(f"{n} 0 obj\n{o}\nendobj\n".encode())
    xref = out.tell()
    out.write(f"xref\n0 {len(objs) + 1}\n0000000000 65535 f \n".encode())
    for off in offsets:
        out.write(f"{off:010d} 00000 n \n".encode())
    out.write(f"trailer\n<< /Size {len(objs) + 1} /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n".encode())
    open(path, "wb").write(out.getvalue())
pdf("doc.pdf", ["First page", "Second page"])
with zipfile.ZipFile("archive.zip", "w") as z:
    z.writestr("readme.txt", "Hello from the archive\n")
    z.writestr("pictures/one.svg", "<svg xmlns='http://www.w3.org/2000/svg'/>")
    z.writestr("pictures/two.txt", "x" * 2048)
with tarfile.open("bundle.tar.gz", "w:gz") as t:
    for name, data in [("project/main.c", b"int main(void) { return 0; }\n"), ("project/docs/notes.md", b"# Notes\n")]:
        info = tarfile.TarInfo(name)
        info.size = len(data)
        t.addfile(info, io.BytesIO(data))
PY

# ---- text, code, Markdown --------------------------------------------------------------
cat > code.py <<'PY'
#!/usr/bin/env python3
"""A small test program."""


def greet(name: str) -> str:
    return f"Hello, {name}!"


if __name__ == "__main__":
    for who in ("world", "test"):
        print(greet(who))
PY
cat > main.cpp <<'CPP'
#include <iostream>

// a test file
int main()
{
    const int answer = 42;
    std::cout << "The answer is " << answer << std::endl;
    return 0;
}
CPP
cat > README.md <<'MD'
# Test notes

Some *emphasis*, some **bold** text and `inline code`.

- first item
- second item

| Name | Value |
|------|-------|
| a    | 1     |

> A quote at the end.

![remote picture](http://127.0.0.1:9/pixel.png) stays text: a document loads no pictures.
MD

# ---- a font, a 3D model, a folder, something unknown -------------------------------------
# the smallest TrueType font of the system
FONT=$(fc-list --format '%{file}\n' ':fontformat=TrueType' 2>/dev/null | grep -iE '\.ttf$' |
       while read -r f; do stat -c '%s %n' "$f"; done | sort -n | head -1 | cut -d' ' -f2-)
[ -n "$FONT" ] && cp "$FONT" font.ttf
cat > cube.obj <<'OBJ'
# a cube
v -1 -1 -1
v 1 -1 -1
v 1 1 -1
v -1 1 -1
v -1 -1 1
v 1 -1 1
v 1 1 1
v -1 1 1
f 4 3 2 1
f 6 7 8 5
f 2 6 5 1
f 3 7 6 2
f 4 8 7 3
f 8 4 1 5
OBJ
mkdir -p Folder/inner
echo one >Folder/a.txt
echo two >Folder/b.txt
echo three >Folder/inner/c.txt
head -c 4096 /dev/urandom >data.bin

# ---- video and music, if ffmpeg is there --------------------------------------------------
FFMPEG=()
if toolbox run -c "$TOOLBOX" which ffmpeg >/dev/null 2>&1; then FFMPEG=(toolbox run -c "$TOOLBOX" ffmpeg)
elif command -v ffmpeg >/dev/null; then FFMPEG=(ffmpeg)
fi
if [ ${#FFMPEG[@]} -gt 0 ]; then
    "${FFMPEG[@]}" -loglevel error -y -f lavfi -i testsrc=size=320x240:rate=15 -t 2 -pix_fmt yuv420p "$DIR/clip.mp4" </dev/null
    "${FFMPEG[@]}" -loglevel error -y -f lavfi -i sine=frequency=440:duration=2 -metadata title="Test Tone" -metadata artist="Test Artist" "$DIR/song.mp3" </dev/null
else
    echo "NOTE: no ffmpeg in the toolbox or on the host – video and music are not tested"
fi
