# KOSISTUDIO brochure

A3 → A4 bi-fold B2B brochure. Static site, hosted on Cloudflare Pages.

- `/` → `brochure.html` (screen review: reading order, bleed/TrimBox, crease gutter, spot UV simulation)
- `spot_uv_mask.html` — spot UV plate
- `build/KOSISTUDIO_brochure_A3_PDFX4.pdf` — print PDF (PDF/X-4, CMYK)
- `build_print_pdf.sh` — rebuilds the print PDFs (see `README-PRINT.md`)

Cloudflare Pages: framework preset **None**, build command **empty**, build output directory **/** (leave empty).
