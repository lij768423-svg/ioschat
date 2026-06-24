from __future__ import annotations

import json
import re
from pathlib import Path

import numpy as np
from PIL import Image
from docx import Document
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Inches, Pt, RGBColor


BASE = Path(__file__).resolve().parent
OCR_JSON = BASE / "ocr_chars.json"
IMAGE_DIR = BASE / "images"
OUT = Path("/Users/lijunjie/Downloads/slides_ocr_colored.docx")
LOCAL_OUT = Path("/Users/lijunjie/ioschat/Hermes/output/docx/slides_ocr_colored.docx")


NOISE_RE = re.compile(
    r"^(?:[A-Za-z]$|[·\.\-_=+]+|[①②③④⑤⑥⑦⑧⑨⑩©囚门日：:0nA\s+\-\.]+|"
    r".*新思想速成课.*|.*思想速成课.*|\\d+/\\d+)$"
)


def set_run_font(run, name="Arial", size=11, color="000000", bold=False):
    run.font.name = name
    run._element.rPr.rFonts.set(qn("w:ascii"), name)
    run._element.rPr.rFonts.set(qn("w:hAnsi"), name)
    run._element.rPr.rFonts.set(qn("w:eastAsia"), "SimSun")
    run.font.size = Pt(size)
    run.font.color.rgb = RGBColor.from_string(color)
    run.bold = bold


def set_highlight_color(run, color: str):
    # Word has a limited built-in highlight palette. Use subtle OOXML shading so
    # red/blue OCR emphasis can match the source more closely than wdColorIndex.
    rpr = run._r.get_or_add_rPr()
    shd = OxmlElement("w:shd")
    shd.set(qn("w:val"), "clear")
    shd.set(qn("w:color"), "auto")
    shd.set(qn("w:fill"), color)
    rpr.append(shd)


def pixel_color(arr, box):
    h, w = arr.shape[:2]
    x0 = max(0, int(box["x"] * w) - 2)
    x1 = min(w, int((box["x"] + box["w"]) * w) + 2)
    y0 = max(0, int((1 - box["y"] - box["h"]) * h) - 2)
    y1 = min(h, int((1 - box["y"]) * h) + 2)
    if x1 <= x0 or y1 <= y0:
        return "black"
    crop = arr[y0:y1, x0:x1, :3].astype(np.int16)
    # Restrict to ink-ish pixels, ignoring white paper and pale UI chrome.
    ink = crop[np.any(crop < 205, axis=2)]
    if ink.size == 0:
        return "black"
    r, g, b = ink[:, 0], ink[:, 1], ink[:, 2]
    red = np.mean((r > b + 25) & (r > g + 18) & (r > 105))
    blue = np.mean((b > r + 20) & (b > g + 5) & (b > 95))
    if red > 0.10:
        return "red"
    if blue > 0.10:
        return "blue"
    return "black"


def line_is_noise(line):
    text = line["text"].strip()
    if not text:
        return True
    # Vision coordinates use origin at bottom-left. Filter the app toolbar and
    # bottom slide/page counter noise without dropping real low-position content.
    if line["y"] > 0.845:
        return True
    if line["y"] < 0.03 and re.match(r"^\\d+/?\\d*$", text):
        return True
    if NOISE_RE.match(text):
        return True
    if len(text) <= 2 and line.get("confidence", 0) <= 0.35 and not re.search(r"[\u4e00-\u9fff]", text):
        return True
    return False


def merge_segments(chars, arr):
    if not chars:
        return []
    segments = []
    for ch in chars:
        text = ch["text"]
        if not text.strip():
            continue
        color = pixel_color(arr, ch)
        if segments and segments[-1][1] == color:
            segments[-1] = (segments[-1][0] + text, color)
        else:
            segments.append((text, color))
    return segments


def set_document_styles(doc):
    section = doc.sections[0]
    section.top_margin = Inches(1)
    section.bottom_margin = Inches(1)
    section.left_margin = Inches(1)
    section.right_margin = Inches(1)

    styles = doc.styles
    normal = styles["Normal"]
    normal.font.name = "Arial"
    normal._element.rPr.rFonts.set(qn("w:eastAsia"), "SimSun")
    normal.font.size = Pt(11)
    normal.paragraph_format.space_after = Pt(8)
    normal.paragraph_format.line_spacing = 1.15

    for style_name, size, color in [
        ("Heading 1", 20, "000000"),
        ("Heading 2", 16, "000000"),
        ("Heading 3", 14, "434343"),
    ]:
        st = styles[style_name]
        st.font.name = "Arial"
        st._element.rPr.rFonts.set(qn("w:eastAsia"), "SimSun")
        st.font.size = Pt(size)
        st.font.color.rgb = RGBColor.from_string(color)
        st.font.bold = False


def add_title(doc):
    p = doc.add_paragraph()
    p.paragraph_format.space_before = Pt(0)
    p.paragraph_format.space_after = Pt(3)
    r = p.add_run("slides OCR 彩色文字稿")
    set_run_font(r, size=26, color="000000", bold=False)

    p = doc.add_paragraph()
    p.paragraph_format.space_after = Pt(12)
    r = p.add_run("来源：slides_deduped.pdf；彩色文字按原图红/蓝/黑墨迹自动识别并着色。")
    set_run_font(r, size=10, color="555555")


def main():
    pages = json.loads(OCR_JSON.read_text())

    doc = Document()
    set_document_styles(doc)
    add_title(doc)

    color_map = {
        "black": ("000000", None),
        "red": ("C00000", "FCE4E4"),
        "blue": ("1155CC", "E8F0FE"),
    }

    for page_idx, page in enumerate(pages, 1):
        heading = doc.add_paragraph(style="Heading 1")
        heading.paragraph_format.space_before = Pt(14)
        heading.paragraph_format.space_after = Pt(6)
        run = heading.add_run(f"第 {page_idx} 页")
        set_run_font(run, size=16, color="000000")

        img_path = Path(page["image"])
        arr = np.asarray(Image.open(img_path).convert("RGB"))
        lines = [l for l in page["lines"] if not line_is_noise(l)]
        lines.sort(key=lambda l: (-(l["y"] + l["h"]), l["x"]))

        if not lines:
            p = doc.add_paragraph()
            r = p.add_run("[本页未识别出可用文字]")
            set_run_font(r, color="555555")
        for line in lines:
            # Lightly normalize OCR whitespace while leaving punctuation intact.
            segments = merge_segments(line.get("chars") or [], arr)
            if not segments:
                segments = [(line["text"].strip(), "black")]
            p = doc.add_paragraph()
            p.paragraph_format.space_after = Pt(4)
            p.paragraph_format.line_spacing = 1.15
            if line["h"] > 0.065 and len(line["text"]) < 18:
                p.alignment = WD_ALIGN_PARAGRAPH.CENTER
            for text, color in segments:
                r = p.add_run(text)
                font_color, highlight = color_map[color]
                set_run_font(r, size=11, color=font_color)
                if highlight:
                    set_highlight_color(r, highlight)
        if page_idx != len(pages):
            doc.add_page_break()

    LOCAL_OUT.parent.mkdir(parents=True, exist_ok=True)
    doc.save(LOCAL_OUT)
    doc.save(OUT)
    print(OUT)


if __name__ == "__main__":
    main()
