#!/usr/bin/env python3
"""Write a minimal AppIcon.appiconset Contents.json (workaround for Xcode 26.6 actool)."""
import json
import os
import sys

d = sys.argv[1]
os.makedirs(d, exist_ok=True)
png = os.path.join(d, "icon-1024.png")
imgs = []
if os.path.exists(png):
    imgs.append({"filename": "icon-1024.png", "idiom": "universal",
                 "platform": "ios", "size": "1024x1024"})
json.dump({"images": imgs, "info": {"author": "xcode", "version": 1}},
          open(os.path.join(d, "Contents.json"), "w"), indent=2)
print("wrote", os.path.join(d, "Contents.json"), "images:", len(imgs))
