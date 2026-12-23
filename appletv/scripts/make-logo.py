"""Cuts the 62½ out of the station's own test card, with a see-through background."""
import numpy as np
from pathlib import Path
from PIL import Image, ImageFilter
from scipy import ndimage as nd

root = Path(__file__).resolve().parents[2]
card = Image.open(root / 'assets/source/channel62-testcard.jpg').convert('RGB')
rgb = np.asarray(card).astype(int)
r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
yellow = (r > 150) & (g > 150) & (b < 150)
yellow[:200] = yellow[760:] = False
yellow[:, :480] = yellow[:, 1480:] = False
label, count = nd.label(yellow)
size = nd.sum(yellow, label, range(1, count + 1))
digits = nd.binary_closing(np.isin(label, [i + 1 for i, s in enumerate(size) if s > 1500]), iterations=2)
# The logo's own blue edge: up to 12 pixels around the digits.
logo = nd.binary_dilation(digits, iterations=12) & (digits | ((g > 60) & (b > 110)) | nd.binary_dilation(digits, iterations=5))
logo = nd.binary_opening(nd.binary_closing(logo, iterations=2), iterations=2)
alpha = Image.fromarray((logo * 255).astype('uint8')).filter(ImageFilter.GaussianBlur(1.2))
out = card.copy()
out.putalpha(alpha)
ys, xs = np.where(logo)
box = (xs.min() - 4, ys.min() - 4, xs.max() + 5, ys.max() + 5)
out.crop(box).save(root / 'appletv/app/Channel62TV/Resources/logo.png', optimize=True)

# The same card without the number, for the moment the logo leaves it.
import cv2
near = nd.binary_fill_holes(nd.distance_transform_edt(~logo) < 40)      # the number, its blue edge and its shadow
near[:246] = near[742:] = False
near[690:, :560] = False                                                  # keep the radio
hole = (near * 255).astype('uint8')
small = cv2.resize(np.asarray(card)[..., ::-1], (480, 270), interpolation=cv2.INTER_AREA)
filled = cv2.inpaint(small, cv2.resize(hole, (480, 270), interpolation=cv2.INTER_NEAREST), 6, cv2.INPAINT_TELEA)
filled = cv2.GaussianBlur(cv2.resize(filled, (1920, 1080), interpolation=cv2.INTER_CUBIC), (0, 0), 14)
soft = np.asarray(Image.fromarray(hole).filter(ImageFilter.GaussianBlur(6))).astype(float)[..., None] / 255
empty = np.asarray(card) * (1 - soft) + filled[..., ::-1] * soft
Image.fromarray(empty.astype('uint8')).save(root / 'appletv/app/Channel62TV/Resources/testcard-empty.jpg', quality=88)
print('logo at', box, 'on the card')
