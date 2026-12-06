#!/usr/bin/env bash
# =============================================================================
#  KOSISTUDIO · A3 → A4 bi-fold · press build
#  brochure.html + spot_uv_mask.html  →  PDF/X-4 (FOGRA39 / ISO Coated v2 300 %)
#  + Ghostscript FOGRA39 normalisation, ink-coverage check, TAC check, tiffsep plates
#
#  Requires: WeasyPrint ≥ 69 (tested 70.0), Ghostscript ≥ 10, Python 3 + Pillow (ImageCms),
#            pikepdf (pip install pikepdf: press marks outside the bleed), numpy (optional: TAC limit/check)
#  Usage:    ./build_print_pdf.sh            (plates at 150 dpi)
#            PLATE_DPI=300 ./build_print_pdf.sh
# =============================================================================
set -euo pipefail
cd "$(dirname "$0")"

OUT="build"; WORK="$OUT/.work"; PLATES="$OUT/plates"; DPI="${PLATE_DPI:-150}"
ICC_MAIN="icc/ISOcoated_v2_300_eci.icc"     # ECI profile, preferred by Demago / FOGRA39 300 % TAC
ICC_FALLBACK="icc/FOGRA39L_coated.icc"      # bundled FOGRA39L characterisation (330 % TAC)
TAC_LIMIT=300

say()  { printf '\n\033[1m▸ %s\033[0m\n' "$*"; }
warn() { printf '\033[33m⚠ %s\033[0m\n' "$*"; }
need() { command -v "$1" >/dev/null 2>&1 || { printf '\033[31m✗ Missing %s — %s\033[0m\n' "$1" "$2" >&2; exit 1; }; }

need weasyprint "pip install 'weasyprint>=69'"
need gs         "install Ghostscript 10+ (brew install ghostscript · apt install ghostscript)"
need python3    "install Python 3"
python3 -c "import PIL.ImageCms" 2>/dev/null || { echo "✗ Pillow with ImageCms is required: pip install pillow" >&2; exit 1; }
HAVE_PIKEPDF=0; python3 -c "import pikepdf" 2>/dev/null && HAVE_PIKEPDF=1

rm -rf "$OUT"; mkdir -p "$WORK/assets" "$PLATES"

# -----------------------------------------------------------------------------
say "1/7  Output colour profile"
if [[ -f "$ICC_MAIN" ]]; then PROFILE="$ICC_MAIN"
else
  PROFILE="$ICC_FALLBACK"
  warn "$ICC_MAIN not found, building with $ICC_FALLBACK."
  warn "For the final file, put ISOcoated_v2_300_eci.icc (ECI offset profiles, eci.org) into ./icc/ and rebuild."
fi
echo "  profile: $PROFILE"

# -----------------------------------------------------------------------------
say "2/7  Images sRGB → CMYK (relative colorimetric + black point compensation, TAC ≤ ${TAC_LIMIT} %)"
python3 - "$PROFILE" "$WORK/assets" "$TAC_LIMIT" <<'PY'
import sys, glob, os
from PIL import Image, ImageCms
prof, out, tac = sys.argv[1], sys.argv[2], float(sys.argv[3])
srgb = ImageCms.createProfile('sRGB'); dst = ImageCms.getOpenProfile(prof)
xf = ImageCms.buildTransform(srgb, dst, 'RGB', 'CMYK', renderingIntent=ImageCms.Intent.RELATIVE_COLORIMETRIC,
                             flags=ImageCms.Flags.BLACKPOINTCOMPENSATION)
try: import numpy as np
except ImportError: np = None
for p in sorted(glob.glob('assets/*.png')):
    im = ImageCms.applyTransform(Image.open(p).convert('RGB'), xf)
    note = ''
    if np is not None:
        a = np.asarray(im).astype(np.float32); s = a.sum(axis=2) / 2.55
        over = s > tac
        if over.any():   # pull CMY down, keep K, until the sum meets the limit
            k = a[..., 3]; cmy = a[..., :3]; room = np.maximum(tac * 2.55 - k, 0)
            f = np.where(over, room / np.maximum(cmy.sum(axis=2), 1), 1.0)
            a[..., :3] = cmy * f[..., None]; im = Image.fromarray(a.clip(0, 255).astype('uint8'), 'CMYK')
            note = f' · TAC limited on {over.mean()*100:.1f} % of pixels'
    n = os.path.join(out, os.path.basename(p)[:-4] + '.jpg')
    im.save(n, quality=95, dpi=(300, 300), subsampling=0)
    print(f'  {p} → {n} {im.size[0]}×{im.size[1]} px{note}')
PY

# -----------------------------------------------------------------------------
say "3/7  Build copies of the HTML pointing to the CMYK images and the profile in use"
for f in brochure spot_uv_mask; do
  sed -e "s#\./assets/\(asset[0-9][a-z0-9_]*\)\.png#./$WORK/assets/\1.jpg#g" \
      -e "s#\./icc/ISOcoated_v2_300_eci\.icc#./$PROFILE#g" -e "/fonts\.googleapis\.com\|fonts\.gstatic\.com/d" \
      -e "s#marks: crop cross;#marks: none;#" "$f.html" > ".build_$f.html"
done

# -----------------------------------------------------------------------------
say "4/7  WeasyPrint → PDF/X-4"
weasyprint --pdf-variant pdf/x-4 .build_brochure.html     "$WORK/brochure_raw.pdf"     2>&1 | grep -v -i "harfbuzz" || true
weasyprint --pdf-variant pdf/x-4 .build_spot_uv_mask.html "$WORK/spot_uv_mask_raw.pdf" 2>&1 | grep -v -i "harfbuzz" || true
# PrinceXML alternative (Prince 15+, device-cmyk() supported natively):
# prince --pdf-profile="PDF/X-4" --pdf-output-intent="$PROFILE" .build_brochure.html     -o "$WORK/brochure_raw.pdf"
# prince --pdf-profile="PDF/X-4" --pdf-output-intent="$PROFILE" .build_spot_uv_mask.html -o "$WORK/spot_uv_mask_raw.pdf"
rm -f .build_brochure.html .build_spot_uv_mask.html

# -----------------------------------------------------------------------------
say "5/7  Press marks outside the bleed (crop, registration, fold) in 4-colour registration"
# WeasyPrint draws `marks: crop cross` INSIDE the 3 mm bleed (under the artwork, unusable for cutting).
# The build copies use marks: none; here the MediaBox grows by 10 mm around the trim and proper marks are
# drawn 3–8 mm outside the trim, identical on the brochure and the spot UV plate so they register.
add_marks() {  # $1 in  $2 out
  if [[ $HAVE_PIKEPDF == 1 ]]; then
    python3 - "$1" "$2" <<'PY'
import sys, pikepdf
src, dst = sys.argv[1:3]; mm = 72 / 25.4
pdf = pikepdf.open(src)
for page in pdf.pages:
    x0, y0, x1, y1 = [float(v) for v in page.TrimBox]
    S = 10 * mm; page.MediaBox = pikepdf.Array([x0 - S, y0 - S, x1 + S, y1 + S])
    if '/CropBox' in page: del page['/CropBox']
    o = [b'q 1 1 1 1 K 0.25 w 0 J']
    L = lambda a, b, c, d: o.append(f'{a:.2f} {b:.2f} m {c:.2f} {d:.2f} l S'.encode())
    off, ln = 3 * mm, 5 * mm
    for x, sx in ((x0, -1), (x1, 1)):
        for y, sy in ((y0, -1), (y1, 1)):
            L(x, y + sy * off, x, y + sy * (off + ln)); L(x + sx * off, y, x + sx * (off + ln), y)
    cx, cy, r, c = (x0 + x1) / 2, (y0 + y1) / 2, 2 * mm, 6.5 * mm
    for px, py in ((cx, y0 - c), (cx, y1 + c), (x0 - c, cy), (x1 + c, cy)):
        k = 0.5523 * r
        o.append(f'{px+r:.2f} {py:.2f} m {px+r:.2f} {py+k:.2f} {px+k:.2f} {py+r:.2f} {px:.2f} {py+r:.2f} c {px-k:.2f} {py+r:.2f} {px-r:.2f} {py+k:.2f} {px-r:.2f} {py:.2f} c '
                 f'{px-r:.2f} {py-k:.2f} {px-k:.2f} {py-r:.2f} {px:.2f} {py-r:.2f} c {px+k:.2f} {py-r:.2f} {px+r:.2f} {py-k:.2f} {px+r:.2f} {py:.2f} c S'.encode())
        L(px - r * 1.6, py, px + r * 1.6, py); L(px, py - r * 1.6, px, py + r * 1.6)
    o.append(b'[1.2 0.8] 0 d')   # fold marks at the A4 crease (x = 210 mm), dashed
    L(cx, y0 - off, cx, y0 - off - ln); L(cx, y1 + off, cx, y1 + off + ln)
    o.append(b'Q')
    page.contents_coalesce()
    page.contents_add(pdf.make_stream(b'q\n'), prepend=True)
    page.contents_add(pdf.make_stream(b'\nQ\n' + b'\n'.join(o) + b'\n'))
rgb = sum(1 for page in pdf.pages for _, op in pikepdf.parse_content_stream(page) if str(op) in ('rg', 'RG'))
pdf.save(dst, compress_streams=True, object_stream_mode=pikepdf.ObjectStreamMode.generate)
print(f'  {dst}: marks added · RGB colour operators: {rgb}')
PY
  else
    warn "pikepdf not installed (pip install pikepdf): $2 is written without printer's marks (bleed and TrimBox are intact)."
    cp "$1" "$2"
  fi
}
add_marks "$WORK/brochure_raw.pdf"     "$OUT/KOSISTUDIO_brochure_A3_PDFX4.pdf"
add_marks "$WORK/spot_uv_mask_raw.pdf" "$OUT/KOSISTUDIO_spot_uv_mask_A3_PDFX4.pdf"

# -----------------------------------------------------------------------------
say "6/7  Ghostscript: FOGRA39 normalised copy + ink coverage"
GS_CMYK=(-dNOPAUSE -dBATCH -dQUIET -sDEVICE=pdfwrite -dCompatibilityLevel=1.6 -dPDFSETTINGS=/prepress
         -sColorConversionStrategy=CMYK -sProcessColorModel=DeviceCMYK -sOutputICCProfile="$PROFILE"
         -dRenderIntent=1 -dAutoRotatePages=/None -dDownsampleColorImages=false -dDownsampleGrayImages=false
         -dEncodeColorImages=true -dAutoFilterColorImages=false -sColorImageFilter=FlateEncode)
gs "${GS_CMYK[@]}" -o "$OUT/KOSISTUDIO_brochure_A3_FOGRA39_gs.pdf" "$OUT/KOSISTUDIO_brochure_A3_PDFX4.pdf"
echo "  ink coverage per page (C M Y K, fraction of page area):"
gs -q -dNOPAUSE -dBATCH -sDEVICE=inkcov -o - "$OUT/KOSISTUDIO_brochure_A3_PDFX4.pdf" | sed 's/^/    brochure  /'
gs -q -dNOPAUSE -dBATCH -sDEVICE=inkcov -o - "$OUT/KOSISTUDIO_spot_uv_mask_A3_PDFX4.pdf" | sed 's/^/    spot UV   /'

# -----------------------------------------------------------------------------
say "7/7  Separations (tiffsep, ${DPI} dpi) + TAC check"
gs -q -dNOPAUSE -dBATCH -sDEVICE=tiffsep -r"$DPI" -o "$PLATES/brochure_p%d.tif"     "$OUT/KOSISTUDIO_brochure_A3_PDFX4.pdf"
gs -q -dNOPAUSE -dBATCH -sDEVICE=tiffsep -r"$DPI" -o "$PLATES/spot_uv_mask_p%d.tif" "$OUT/KOSISTUDIO_spot_uv_mask_A3_PDFX4.pdf"
python3 - "$PLATES" "$TAC_LIMIT" "$DPI" <<'PY'
import sys, glob, re
from PIL import Image
d, lim, dpi = sys.argv[1], float(sys.argv[2]), float(sys.argv[3])
cut = round(7.6 * dpi / 25.4)   # skip the slug: media is trim + 10 mm, bleed is trim + 3 mm, marks start at 3 mm
try: import numpy as np
except ImportError: print('  numpy not installed: TAC check skipped (plates are written)'); sys.exit()
for comp in sorted(glob.glob(f'{d}/brochure_p*.tif')):
    if '(' in comp: continue
    base = comp[:-4]; tot = None
    for ink in ('Cyan', 'Magenta', 'Yellow', 'Black'):
        a = 255 - np.asarray(Image.open(f'{base}({ink}).tif').convert('L')).astype(np.float32)
        tot = a if tot is None else tot + a
    tac = tot[cut:-cut, cut:-cut] / 2.55
    print(f'  {base.split("/")[-1]} (inside bleed): max TAC {tac.max():.0f} % · area over {lim:.0f} %: {(tac > lim + 2).mean()*100:.2f} %')
PY

cat <<EOF

✔ Done.
  Send to the printer:
    $OUT/KOSISTUDIO_brochure_A3_PDFX4.pdf        PDF/X-4, DeviceCMYK, output intent $(basename "$PROFILE")
    $OUT/KOSISTUDIO_spot_uv_mask_A3_PDFX4.pdf    spot UV plate, 100 % K = varnish
  Also written:
    $OUT/KOSISTUDIO_brochure_A3_FOGRA39_gs.pdf   Ghostscript-normalised CMYK copy (for printers who refuse PDF/X-4)
    $PLATES/                                      Cyan / Magenta / Yellow / Black separations per page
EOF
