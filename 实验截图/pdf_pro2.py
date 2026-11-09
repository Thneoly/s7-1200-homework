
import sys
sys.stdout.reconfigure(encoding="utf-8", errors="replace")
import fitz, os

jobs = [
    (r"D:\PLC\s7-1200-homework\01-课程资料\作业1：液压站的应用实验概述.pdf", "gaisu"),
    (r"D:\PLC\s7-1200-homework\01-课程资料\S7-1200 作业一要求.pdf", "yaoqiu"),
]
for path, tag in jobs:
    doc = fitz.open(path)
    outd = rf"D:\PLC\s7-1200-homework\实验截图\pdfpages_{tag}"
    os.makedirs(outd, exist_ok=True)
    print(f"##### {tag}: {len(doc)} pages")
    for i, page in enumerate(doc):
        txt = page.get_text().strip()
        imgs = page.get_images(full=True)
        # render page at 2x for OCR
        pix = page.get_pixmap(matrix=fitz.Matrix(2, 2))
        rp = os.path.join(outd, f"page_{i+1:02d}.png")
        pix.save(rp)
        print(f"--- page {i+1}: text {len(txt)} chars, {len(imgs)} images, render {pix.width}x{pix.height}")
        print(txt[:800])
        print()
        # save embedded images properly
        for j, im in enumerate(imgs):
            xref = im[0]
            base = doc.extract_image(xref)
            ext = base["ext"]
            ip = os.path.join(outd, f"page{i+1:02d}_im{j}.{ext}")
            open(ip, "wb").write(base["image"])
    doc.close()
