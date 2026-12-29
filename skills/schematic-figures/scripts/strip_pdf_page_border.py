# Visio 2016's ExportAsFixedFormat always strokes a 0.75 pt rectangle around the page
# (marked content MCID 0), even with the page sheet's LinePattern set to 0. Remove it.
# Usage: python strip_pdf_page_border.py file.pdf
import re, sys, pymupdf

path = sys.argv[1]
doc = pymupdf.open(path)
page = doc[0]
W, H = page.rect.width, page.rect.height
num = r"(-?[\d.]+)"
removed = 0
for x in page.get_contents():
    s = doc.xref_stream(x).decode("latin-1")
    def drop(m):
        global removed
        w, h = float(m.group(3)), float(m.group(4))
        if removed == 0 and abs(w - W) < 1 and abs(h - H) < 1:
            removed += 1
            return ""
        return m.group(0)
    s2 = re.sub(rf"{num} {num} {num} {num} re\s+S\s+", drop, s)
    if removed:
        doc.update_stream(x, s2.encode("latin-1"))
        break
doc.saveIncr() if removed else None
print(f"page border removed: {bool(removed)}")
