# raw2png.py <in.raw> <width> <height> <RGGB|GRBG|BGGR|GBRG> <out.png> [frames-in-file]
# 10-bit packed Bayer (pRAA, pgAA...) to a rough PNG. Takes the last frame. Needs numpy and Pillow.
import sys, numpy as np
from PIL import Image
f, W, H, pat, out = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4], sys.argv[5]
data = np.fromfile(f, dtype=np.uint8)
frames = int(sys.argv[6]) if len(sys.argv) > 6 else 1
fsz = len(data) // frames
stride = fsz // H
fr = data[(frames-1)*fsz:(frames)*fsz][:stride*H].reshape(H, stride)[:, :W*10//8]
b = fr.reshape(H, -1, 5).astype(np.uint16)
px = np.empty((H, b.shape[1], 4), np.uint16)
for i in range(4):
    px[:, :, i] = (b[:, :, i] << 2) | ((b[:, :, 4] >> (2*i)) & 3)
img = px.reshape(H, W).astype(np.float32)
print("stride", stride, "min/mean/max", img.min(), img.mean(), img.max())
idx = {'RGGB': (0,0,1,1), 'GRBG': (0,1,1,0), 'BGGR': (1,1,0,0), 'GBRG': (1,0,0,1)}[pat]
r = img[idx[0]::2, idx[1]::2]; bl = img[idx[2]::2, idx[3]::2]
g = (img[0::2, 1::2] if pat in ('RGGB','BGGR') else img[0::2, 0::2])
g2 = (img[1::2, 0::2] if pat in ('RGGB','BGGR') else img[1::2, 1::2])
g = (g + g2) / 2
rgb = np.stack([r, g, bl], -1) - 64
rgb = np.clip(rgb, 0, None)
rgb *= np.array([1.9, 1.0, 1.6])  # rough white balance
rgb = rgb / max(np.percentile(rgb, 99.5), 1)
rgb = np.clip(rgb, 0, 1) ** (1/2.2)
Image.fromarray((rgb*255).astype(np.uint8)).save(out)
print("saved", out)
