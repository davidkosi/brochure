# KOSISTUDIO · A3 → A4 bi-fold brochure · press package

## Files
- `brochure.html`: the brochure. Open it in a browser for review (toolbar: reading order, bleed/TrimBox, 20 mm crease gutter, spot UV simulation). Print output is pure HTML/CSS.
- `spot_uv_mask.html`: spot UV plate. 100 % K = varnish. Spread 1 is the front cover wordmark, aperture square and lit LED screen; spread 2 is blank.
- `build_print_pdf.sh`: builds both PDFs, then runs the colour, ink and separation checks.
- `assets/`: the four images, pre-cropped to the exact frame ratios so `object-fit: cover` is an exact fit and the UV mask registers.
- `fonts/`: Plus Jakarta Sans, Instrument Serif, JetBrains Mono (OFL), embedded into the PDF.
- `icc/FOGRA39L_coated.icc`: bundled fallback profile.
- `build/`: the PDFs from the last build (proofs).

## Build
```
pip install "weasyprint>=69" pillow numpy pikepdf
# + Ghostscript 10 (brew install ghostscript / apt install ghostscript)
./build_print_pdf.sh
```
Send to the printer: `build/KOSISTUDIO_brochure_A3_PDFX4.pdf` and `build/KOSISTUDIO_spot_uv_mask_A3_PDFX4.pdf`.

## What the build does
1. Uses `icc/ISOcoated_v2_300_eci.icc` if present, otherwise the bundled FOGRA39L profile.
2. Converts the PNG images sRGB → CMYK (relative colorimetric + BPC) and limits TAC to 300 %.
3. WeasyPrint → **PDF/X-4** with the output intent. All vector colour is DeviceCMYK; body text under 12 pt is 100 % K.
4. Draws crop marks, registration crosses and fold marks **outside** the 3 mm bleed, in registration colour. WeasyPrint draws `marks: crop cross` inside the bleed, under the artwork, so the build switches those off. The MediaBox grows by 10 mm; TrimBox and BleedBox stay exact.
5. Ghostscript: makes a FOGRA39-normalised copy, reports ink coverage, writes `tiffsep` plates, checks TAC.

## Before you print
- **ICC:** download `ISOcoated_v2_300_eci.icc` (ECI offset profiles, eci.org) into `icc/` and rebuild.
- **Phone:** replace `+386 [VAŠA ŠTEVILKA]` in `brochure.html`.
- **QR:** points to `https://www.kosistudio.si` (placeholder). Regenerate it for the showreel URL.
- **Claims:** check every hardware claim against what you actually bought: Nationstar gold-wire, 14–16 bit, Mean Well / G-Energy, CE / RoHS, P2.6 fleet, VX600, own floor truss.
- **Images:** the images are AI renders. Replace them with photos of your own installations before you call them "primeri postavitev".
- **Moving elements:** if you move the logo or the cover image, edit both HTML files. The UV coordinates are in `spot_uv_mask.html`.
- **CMYK syntax:** use `device-cmyk(C% M% Y% K%)` (spaces). WeasyPrint rejects the comma form and silently falls back to RGB.
