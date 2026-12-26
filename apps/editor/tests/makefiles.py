#!/usr/bin/env python3
# Test files for tests/run.sh: a small project in several languages, files
# in each encoding and with CRLF, a large file, a binary file. Only made-up
# content.
#
#   makefiles.py <folder>
#
# SPDX-License-Identifier: GPL-2.0-or-later
import os
import sys

root = sys.argv[1]
proj = os.path.join(root, "Projekt")
os.makedirs(os.path.join(proj, "src"), exist_ok=True)
os.makedirs(os.path.join(proj, "docs"), exist_ok=True)
os.makedirs(os.path.join(proj, ".git"), exist_ok=True)
os.makedirs(os.path.join(root, "Kodierung"), exist_ok=True)


def write(path, data, mode="w", **kw):
    with open(path, mode, **kw) as f:
        f.write(data)


write(os.path.join(proj, "src", "main.cpp"), """// A small program for the editor test
#include <iostream>
#include <vector>

namespace demo {
struct Point {
    int x = 0;
    int y = 0;
};

int sum(const std::vector<int> &values)
{
    int total = 0;
    for (int v : values) {
        total += v; // TODO: overflow
    }
    return total;
}
}

int main()
{
    std::vector<int> numbers{3, 1, 4, 1, 5, 9, 2, 6};
    std::cout << "Sum: " << demo::sum(numbers) << std::endl;
    return 0;
}
""")
write(os.path.join(proj, "src", "tool.py"), """#!/usr/bin/env python3
\"\"\"Counts words in a text.\"\"\"
import sys


def count(text):
    words = {}
    for word in text.split():
        words[word] = words.get(word, 0) + 1  # TODO: ignore case
    return words


if __name__ == "__main__":
    print(count(sys.stdin.read()))
""")
# a script without a file extension: the language comes from the first line
write(os.path.join(proj, "build"), "#!/bin/bash\nset -e\necho \"building…\"\nmake -j4\n")
os.chmod(os.path.join(proj, "build"), 0o755)
write(os.path.join(proj, "docs", "README.md"), "# Projekt\n\nA *test* project with **sample** files.\n\n- one\n- two\n\n```sh\n./build\n```\n")
write(os.path.join(proj, "docs", "config.json"), '{\n    "name": "Projekt",\n    "version": 2,\n    "tags": ["demo", "test"]\n}\n')
write(os.path.join(proj, "notes.txt"), "Shopping list\n  apples\n  pears\nTODO: call the plumber\n")
write(os.path.join(proj, ".git", "config"), "[core]\n\tTODO = hidden\n")

# encodings and line endings
k = os.path.join(root, "Kodierung")
text = "Grüße aus Köln – äöü ß €\nZweite Zeile\n"
write(os.path.join(k, "utf8.txt"), text.encode("utf-8"), "wb")
write(os.path.join(k, "utf8bom.txt"), b"\xef\xbb\xbf" + text.encode("utf-8"), "wb")
write(os.path.join(k, "utf16le.txt"), b"\xff\xfe" + text.encode("utf-16-le"), "wb")
write(os.path.join(k, "utf16be.txt"), b"\xfe\xff" + text.encode("utf-16-be"), "wb")
latin = "Grüße aus Köln – äöü ß\n".replace("–", "-")
write(os.path.join(k, "latin1.txt"), latin.encode("latin-1"), "wb")
write(os.path.join(k, "crlf.txt"), b"first line\r\nsecond line\r\nthird line\r\n", "wb")
write(os.path.join(k, "mixed.txt"), b"one\r\ntwo\nthree\r\n", "wb")
write(os.path.join(k, "readonly.txt"), b"write-protected\n", "wb")
os.chmod(os.path.join(k, "readonly.txt"), 0o444)
write(os.path.join(k, "program.bin"), bytes(range(256)) * 16, "wb")

# a large C file (about 5 MB)
lines = []
size = 0
i = 0
while size < 5_000_000:
    i += 1
    line = f"int function_{i}(int a, int b) {{ return a * {i} + b; /* line {i} */ }}\n"
    lines.append(line)
    size += len(line)
write(os.path.join(root, "large.c"), "".join(lines))
# a medium one that is still highlighted (about 600 KB)
write(os.path.join(root, "medium.cpp"), "".join(lines[:9000]))
