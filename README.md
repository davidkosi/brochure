# KOSISTUDIO brochure

A3 → A4 bi-fold B2B brochure. Static site on Cloudflare (Workers static assets), served from `public/`.

- `/` → `brochure.html`: SL / EN / HR switch (`/#sl`, `/#en`, `/#hr`), text editing per language (Uredi besedilo → Shrani HTML), PDF export, 3D preview, A4 reading order, bleed and crease guides, spot UV simulation
- `/spot_uv_mask.html` — spot UV plate
- `/build/KOSISTUDIO_brochure_A3_{SL,EN,HR}_PDFX4.pdf` — print PDFs per language (PDF/X-4, CMYK)
- `public/build_print_pdf.sh` — rebuilds the print PDFs (see `public/README-PRINT.md`; not deployed)

Cloudflare: build command empty, deploy command `npx wrangler deploy` (default). `name` in `wrangler.jsonc` must match the Worker name.
