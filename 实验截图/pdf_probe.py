
import sys
sys.stdout.reconfigure(encoding="utf-8", errors="replace")
import re, zlib, os

def png_unfilter(data, w, h, bpp):
    stride = w * bpp
    out = bytearray()
    prev = bytearray(stride)
    i = 0
    for row in range(h):
        if i >= len(data): break
        ft = data[i]; i += 1
        line = bytearray(data[i:i+stride]); i += stride
        if len(line) < stride: break
        for x in range(stride):
            a = line[x-bpp] if x >= bpp else 0
            b = prev[x]
            c = prev[x-bpp] if x >= bpp else 0
            if ft == 1: line[x] = (line[x] + a) & 255
            elif ft == 2: line[x] = (line[x] + b) & 255
            elif ft == 3: line[x] = (line[x] + (a + b)//2) & 255
            elif ft == 4:
                p = a + b - c
                pa, pb, pc = abs(p-a), abs(p-b), abs(p-c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[x] = (line[x] + pr) & 255
        out += line
        prev = line
    return bytes(out)

def extract_images(path, outdir):
    data = open(path, "rb").read()
    os.makedirs(outdir, exist_ok=True)
    results = []
    for m in re.finditer(rb"(\d+)\s+0\s+obj(.*?)endobj", data, re.S):
        body = m.group(2)
        if b"/Image" not in body: continue
        try:
            w = int(re.search(rb"/Width\s+(\d+)", body).group(1))
            h = int(re.search(rb"/Height\s+(\d+)", body).group(1))
        except Exception:
            continue
        cs_m = re.search(rb"/ColorSpace\s*/?(DeviceRGB|DeviceGray|DeviceCMYK|Indexed)", body)
        cs = cs_m.group(1).decode() if cs_m else "DeviceRGB"
        sm = re.search(rb"stream\r?\n", body)
        if not sm: continue
        raw = body[sm.end():]
        raw = raw[:raw.rfind(b"endstream")] if b"endstream" in raw else raw
        filt = b"DCTDecode" in body
        pred = re.search(rb"/Predictor\s+(\d+)", body)
        name = f"img_{m.group(1).decode()}_{w}x{h}"
        try:
            if filt:
                p = os.path.join(outdir, name + ".jpg")
                open(p, "wb").write(raw)
                results.append((p, w, h, "jpg"))
            else:
                dec = zlib.decompress(raw)
                bpc = int(re.search(rb"/BitsPerComponent\s+(\d+)", body).group(1)) if b"/BitsPerComponent" in body else 8
                if bpc != 8: continue
                if pred and int(pred.group(1)) >= 10 and not (w*bppcheck(cs)*h == len(dec)):
                    bpp = {"DeviceGray":1,"DeviceRGB":3,"DeviceCMYK":4}.get(cs,3)
                    dec2 = png_unfilter(dec, w, h, bpp)
                    if len(dec2) >= w*h*bpp: dec = dec2
                bpp = {"DeviceGray":1,"DeviceRGB":3,"DeviceCMYK":4}.get(cs,3)
                if len(dec) < w*h*bpp: continue
                from PIL import Image
                mode = {"DeviceGray":"L","DeviceRGB":"RGB","DeviceCMYK":"CMYK"}.get(cs,"RGB")
                im = Image.frombytes(mode, (w, h), dec[:w*h*bpp])
                p = os.path.join(outdir, name + ".png")
                im.save(p)
                results.append((p, w, h, mode))
        except Exception as e:
            print("skip", name, "err", str(e)[:60])
    return results

for pdf, tag in [("作业1：液压站的应用实验概述.pdf","gaisu"), ("S7-1200 作业一要求.pdf","yaoqiu")]:
    out = rf"D:\PLC\s7-1200-homework\实验截图\pdfimgs_{tag}"
    imgs = extract_images(rf"D:\PLC\s7-1200-homework\01-课程资料\{pdf}", out)
    print(f"### {pdf}: {len(imgs)} images")
    for p, w, h, mode in imgs:
        print(f"  {os.path.basename(p)} {w}x{h} {mode}")
