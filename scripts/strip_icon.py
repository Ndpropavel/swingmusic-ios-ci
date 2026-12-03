#!/usr/bin/env python3
"""Remove every line referencing the Icon Composer bundle from project.pbxproj.

Xcode 26.6's actool crashes on the .icon bundle ("attempt to insert nil object"),
and the pbxproj keeps referring to it by name even after the folder is deleted.
Dropping the file reference + the build-file entry makes actool compile only
Assets.xcassets.
"""
import sys

path = sys.argv[1]
lines = open(path).read().splitlines(keepends=True)
out, dropped = [], 0
for line in lines:
    if "AppIcon.icon" in line:
        dropped += 1
        continue
    out.append(line)
open(path, "w").write("".join(out))
print(f"dropped {dropped} lines referencing AppIcon.icon")
