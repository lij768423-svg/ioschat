from __future__ import annotations

from pathlib import Path

from docx import Document
from docx.enum.section import WD_SECTION
from docx.enum.table import WD_TABLE_ALIGNMENT, WD_CELL_VERTICAL_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Inches, Pt, RGBColor


OUT = Path("/Users/lijunjie/Downloads/slides_notes_formatted.docx")
LOCAL_OUT = Path("/Users/lijunjie/ioschat/Hermes/output/docx/slides_notes_formatted.docx")

BLUE = "1155CC"
HEAD_BLUE = "2E74B5"
HEAD_DARK = "1F4D78"
RED = "C00000"
MUTED = "666666"
BLACK = "000000"
FILL_BLUE = "E8EEF5"
FILL_RED = "FCE4E4"
FILL_GRAY = "F5F7FA"


def set_font(run, size=11, color=BLACK, bold=False, name="Calibri"):
    run.font.name = name
    run._element.rPr.rFonts.set(qn("w:ascii"), name)
    run._element.rPr.rFonts.set(qn("w:hAnsi"), name)
    run._element.rPr.rFonts.set(qn("w:eastAsia"), "PingFang SC")
    run.font.size = Pt(size)
    run.font.color.rgb = RGBColor.from_string(color)
    run.bold = bold


def shade(element, fill):
    shd = OxmlElement("w:shd")
    shd.set(qn("w:val"), "clear")
    shd.set(qn("w:color"), "auto")
    shd.set(qn("w:fill"), fill)
    element._tc.get_or_add_tcPr().append(shd)


def run_shade(run, fill):
    rpr = run._r.get_or_add_rPr()
    shd = OxmlElement("w:shd")
    shd.set(qn("w:val"), "clear")
    shd.set(qn("w:color"), "auto")
    shd.set(qn("w:fill"), fill)
    rpr.append(shd)


def set_cell_margins(cell, top=80, start=120, bottom=80, end=120):
    tc = cell._tc
    tcPr = tc.get_or_add_tcPr()
    tcMar = tcPr.first_child_found_in("w:tcMar")
    if tcMar is None:
        tcMar = OxmlElement("w:tcMar")
        tcPr.append(tcMar)
    for m, v in [("top", top), ("start", start), ("bottom", bottom), ("end", end)]:
        node = tcMar.find(qn(f"w:{m}"))
        if node is None:
            node = OxmlElement(f"w:{m}")
            tcMar.append(node)
        node.set(qn("w:w"), str(v))
        node.set(qn("w:type"), "dxa")


def table_width(table, widths_in):
    table.alignment = WD_TABLE_ALIGNMENT.LEFT
    table.autofit = False
    tbl = table._tbl
    tblPr = tbl.tblPr
    tblW = tblPr.find(qn("w:tblW"))
    if tblW is None:
        tblW = OxmlElement("w:tblW")
        tblPr.append(tblW)
    total = int(sum(widths_in) * 1440)
    tblW.set(qn("w:w"), str(total))
    tblW.set(qn("w:type"), "dxa")
    grid = tbl.tblGrid
    if grid is None:
        grid = OxmlElement("w:tblGrid")
        tbl.append(grid)
    for child in list(grid):
        grid.remove(child)
    for w_in in widths_in:
        col = OxmlElement("w:gridCol")
        col.set(qn("w:w"), str(int(w_in * 1440)))
        grid.append(col)
    for row in table.rows:
        for idx, cell in enumerate(row.cells):
            cell.width = Inches(widths_in[idx])
            tcW = cell._tc.get_or_add_tcPr().find(qn("w:tcW"))
            if tcW is None:
                tcW = OxmlElement("w:tcW")
                cell._tc.get_or_add_tcPr().append(tcW)
            tcW.set(qn("w:w"), str(int(widths_in[idx] * 1440)))
            tcW.set(qn("w:type"), "dxa")
            cell.vertical_alignment = WD_CELL_VERTICAL_ALIGNMENT.CENTER
            set_cell_margins(cell)


def p_text(p, parts, size=11):
    for text, color, bold in parts:
        r = p.add_run(text)
        set_font(r, size=size, color=color, bold=bold)
        if color == RED:
            run_shade(r, FILL_RED)
        elif color == BLUE:
            run_shade(r, "E8F0FE")


def add_heading(doc, text, level=1):
    p = doc.add_paragraph(style=f"Heading {level}")
    p.paragraph_format.keep_with_next = True
    run = p.add_run(text)
    if level == 1:
        set_font(run, size=16, color=HEAD_BLUE, bold=True)
    elif level == 2:
        set_font(run, size=13, color=HEAD_BLUE, bold=True)
    else:
        set_font(run, size=12, color=HEAD_DARK, bold=True)
    return p


def add_note(doc, label, text):
    table = doc.add_table(rows=1, cols=1)
    table_width(table, [6.5])
    cell = table.cell(0, 0)
    shade(cell, FILL_GRAY)
    p = cell.paragraphs[0]
    p.paragraph_format.space_after = Pt(0)
    p_text(p, [(label + "：", HEAD_DARK, True), (text, MUTED, False)], size=10)


def add_kv_table(doc, rows):
    table = doc.add_table(rows=1, cols=2)
    table.style = "Table Grid"
    table_width(table, [1.55, 4.95])
    hdr = table.rows[0].cells
    hdr[0].text = "关键词"
    hdr[1].text = "速记内容"
    for c in hdr:
        shade(c, FILL_BLUE)
        for p in c.paragraphs:
            p.paragraph_format.space_after = Pt(0)
            for r in p.runs:
                set_font(r, size=10.5, color=HEAD_DARK, bold=True)
    for key, value_parts in rows:
        cells = table.add_row().cells
        cells[0].text = ""
        p = cells[0].paragraphs[0]
        p.paragraph_format.space_after = Pt(0)
        p_text(p, [(key, BLUE, True)], size=10.5)
        p = cells[1].paragraphs[0]
        p.paragraph_format.space_after = Pt(0)
        p_text(p, value_parts, size=10.5)
    doc.add_paragraph().paragraph_format.space_after = Pt(2)


def add_bullet(doc, parts, level=0):
    p = doc.add_paragraph(style="List Bullet")
    p.paragraph_format.left_indent = Inches(0.375 + level * 0.18)
    p.paragraph_format.first_line_indent = Inches(-0.188)
    p.paragraph_format.space_after = Pt(4)
    p_text(p, parts, size=10.8)


def add_numbered(doc, number, parts):
    p = doc.add_paragraph()
    p.paragraph_format.left_indent = Inches(0.38)
    p.paragraph_format.first_line_indent = Inches(-0.20)
    p.paragraph_format.space_after = Pt(4)
    p_text(p, [(f"{number}. ", MUTED, True)] + parts, size=10.8)


def add_answer_block(doc, title, core, points):
    add_heading(doc, title, 2)
    table = doc.add_table(rows=1, cols=1)
    table_width(table, [6.5])
    cell = table.cell(0, 0)
    shade(cell, "FFF6F6")
    p = cell.paragraphs[0]
    p.paragraph_format.space_after = Pt(0)
    p_text(p, [("核心句：", RED, True), (core, BLACK, False)], size=10.8)
    for idx, point in enumerate(points, 1):
        add_numbered(doc, idx, point)


def setup_doc(doc):
    section = doc.sections[0]
    section.page_width = Inches(8.5)
    section.page_height = Inches(11)
    section.top_margin = Inches(0.78)
    section.bottom_margin = Inches(0.72)
    section.left_margin = Inches(0.85)
    section.right_margin = Inches(0.85)
    section.header_distance = Inches(0.492)
    section.footer_distance = Inches(0.492)

    normal = doc.styles["Normal"]
    normal.font.name = "Calibri"
    normal._element.rPr.rFonts.set(qn("w:eastAsia"), "PingFang SC")
    normal.font.size = Pt(11)
    normal.paragraph_format.space_after = Pt(6)
    normal.paragraph_format.line_spacing = 1.25
    for style_name, size, color in [
        ("Heading 1", 16, HEAD_BLUE),
        ("Heading 2", 13, HEAD_BLUE),
        ("Heading 3", 12, HEAD_DARK),
    ]:
        st = doc.styles[style_name]
        st.font.name = "Calibri"
        st._element.rPr.rFonts.set(qn("w:eastAsia"), "PingFang SC")
        st.font.size = Pt(size)
        st.font.color.rgb = RGBColor.from_string(color)
        st.font.bold = True
        st.paragraph_format.space_before = Pt(14 if style_name == "Heading 1" else 10)
        st.paragraph_format.space_after = Pt(6)
        st.paragraph_format.keep_with_next = True


def build():
    doc = Document()
    setup_doc(doc)

    title = doc.add_paragraph()
    title.alignment = WD_ALIGN_PARAGRAPH.CENTER
    title.paragraph_format.space_after = Pt(4)
    r = title.add_run("新思想速成课整理笔记")
    set_font(r, size=22, color=HEAD_DARK, bold=True)

    sub = doc.add_paragraph()
    sub.alignment = WD_ALIGN_PARAGRAPH.CENTER
    sub.paragraph_format.space_after = Pt(12)
    p_text(sub, [("去掉页码、预告、版本说明和 OCR 噪声；红色为重点提醒，蓝色为关键词。", MUTED, False)], size=10)

    add_note(doc, "整理原则", "保留可背诵的考点和答题框架，删除课堂界面、日期、页码、预告、重复半页和明显识别乱码。")

    add_heading(doc, "一、概念速记", 1)
    add_heading(doc, "1. 高频固定搭配", 2)
    add_kv_table(doc, [
        ("必由之路", [("坚持和发展中国特色社会主义：", BLACK, False), ("坚持党的全面领导", RED, True), ("；中华民族伟大复兴：", BLACK, False), ("中国特色社会主义", BLUE, True), ("；中国人民创造历史伟业：", BLACK, False), ("团结奋斗", BLUE, True), ("；新时代发展壮大：", BLACK, False), ("贯彻新发展理念", BLUE, True), ("；党永葆生机活力：", BLACK, False), ("全面从严治党", BLUE, True), ("。", BLACK, False)]),
        ("法宝", [("“两个结合”是我们取得成功的", BLACK, False), ("最大法宝", RED, True), ("；改革开放是大踏步赶上时代的重要法宝；思想建党、理论强党是党的事业发展的重要法宝。", BLACK, False)]),
        ("根基", [("中华文明是站稳脚跟的根基；人民是党执政最深厚的根基；人民是推进现代化最坚实的根基；农业强国是现代化强国的根基；安全是民族复兴的根基。", BLACK, False)]),
        ("基石", [("高水平科技自立自强是国家强盛和民族复兴的战略基石；教育是民族振兴、社会进步的基石；人民民主是社会主义国家的政治基石；基层治理是国家治理的基石。", BLACK, False)]),
        ("主线", [("构建新发展格局：", BLACK, False), ("深化供给侧结构性改革", BLUE, True), ("；国家治理体系现代化：制度建设；民族工作：铸牢中华民族共同体意识；党建：长期执政能力、先进性和纯洁性建设。", BLACK, False)]),
        ("关键", [("维护党中央权威和集中统一领导，关键是维护习近平总书记党中央的核心、全党的核心地位；全面建设社会主义现代化国家，", BLACK, False), ("关键在党、关键在全面从严治党", RED, True), ("；市场经济体制关键是处理好政府和市场关系；教育是根本，科技是关键，人才是基础。", BLACK, False)]),
    ])

    add_heading(doc, "2. 方法论与发展类考点", 2)
    add_kv_table(doc, [
        ("六个必须坚持", [("人民至上、自信自立、守正创新、问题导向、系统观念、胸怀天下。", BLUE, True)]),
        ("高质量发展", [("主线：供给侧结构性改革；根本动力：改革创新；必由之路：高水平科技自立自强；战略基点：新发展格局；必然要求：农业现代化；最终目的：人民幸福。", BLACK, False)]),
        ("乡村振兴", [("总目标：农业农村现代化；总方针：农业农村优先发展；总要求：产业兴旺、生态宜居、乡风文明、治理有效、生活富裕。", BLACK, False)]),
        ("教育", [("根本任务：立德树人；根本问题：培养什么人、怎样培养人、为谁培养人；发展教育的根本尺度：人民满意；教育强国根本目标：为党育人、为国育才。", BLACK, False)]),
        ("法治", [("目标：法治国家；重点任务和主体工程：法治政府；基础：法治社会。科学立法是前提，严格执法是关键，公正司法是重要任务，全民守法是基础工程。", BLACK, False)]),
        ("文化", [("连续性：走自己的路；创新性：进取开拓；统一性：团结、多元一体；包容性：交流互鉴；和平性：不搞霸权、不强加于人。", BLACK, False)]),
        ("民生", [("重要前提：把握民生和发展的关系；工作思路：坚守底线、突出重点、完善制度、引导预期；重中之重：解决群众最关心最直接最现实的利益问题。", BLACK, False)]),
        ("总体国家安全观", [("宗旨：人民安全；根本：政治安全；基础：经济安全；保障：军事、文化、社会安全；依托：国际安全。", BLACK, False)]),
        ("台湾问题", [("根本保证：党中央集中统一领导；大政方针：“和平统一、一国两制”；政治基础：一个中国原则和“九二共识”；实践途径：和平发展、融合发展；战略支撑：决不承诺放弃使用武力。", BLACK, False)]),
    ])

    doc.add_section(WD_SECTION.NEW_PAGE)
    add_heading(doc, "二、必背大题目录", 1)
    add_note(doc, "背诵顺序", "先背每题核心句，再背 3-5 个分论点。答题时用“总-分-总”结构，关键词尽量原样写。")
    for idx, item in enumerate([
        "为什么说“两个结合”是我们取得成功的最大法宝",
        "为什么说改革开放只有进行时、没有完成时",
        "为什么要守好马克思主义魂脉和中华优秀传统文化根脉",
        "中国式现代化的特征和意义",
        "为什么说中国式现代化离不开党的领导",
        "新发展理念的内涵",
        "为什么要坚持调查研究",
        "为什么说江山就是人民、人民就是江山",
        "为什么说绿水青山就是金山银山",
    ], 1):
        add_numbered(doc, idx, [(item, BLACK, False)])

    doc.add_section(WD_SECTION.NEW_PAGE)
    add_heading(doc, "三、大题背诵模板", 1)

    add_answer_block(
        doc,
        "1. “两个结合”为什么是最大法宝",
        "“两个结合”是我们党在探索中国特色社会主义道路中得出的规律性认识，是取得成功的最大法宝。",
        [
            [("理论贡献：", BLUE, True), ("“两个结合”是坚持和发展马克思主义的重大理论贡献，是习近平新时代中国特色社会主义思想的重要来源。", BLACK, False)],
            [("前提：", BLUE, True), ("彼此契合。马克思主义基本原理同中国具体实际、同中华优秀传统文化具有高度契合性。", BLACK, False)],
            [("结果：", BLUE, True), ("互相成就。它拓展了道路根基、历史纵深和理论创新空间。", BLACK, False)],
            [("性质：", BLUE, True), ("不是简单的物理反应，而是深刻的化学变化。", RED, True)],
            [("意义：", BLUE, True), ("体现道路自信、理论自信、制度自信、文化自信，推动党的理论创新达到新高度。", BLACK, False)],
        ],
    )

    add_answer_block(
        doc,
        "2. 改革开放为什么只有进行时、没有完成时",
        "改革开放是决定当代中国命运的关键一招，也是实现中华民族伟大复兴的关键一招。",
        [
            [("根本动力：", BLUE, True), ("全面深化改革开放，是新时代坚持和发展中国特色社会主义的根本动力。", BLACK, False)],
            [("必由之路：", BLUE, True), ("改革开放是坚持和发展中国特色社会主义的必由之路。", BLACK, False)],
            [("规律要求：", BLUE, True), ("生产力发展要求生产关系相适应，上层建筑要同经济基础相适应。", BLACK, False)],
            [("实践经验：", BLUE, True), ("改革开放永无止境，是总结社会主义实践经验得出的重要结论。", BLACK, False)],
            [("时代任务：", BLUE, True), ("面对新阶段机遇挑战，必须全面深化改革开放，推动人的全面发展和事业全面进步。", BLACK, False)],
        ],
    )

    add_answer_block(
        doc,
        "3. 为什么要守好魂脉和根脉",
        "党的理论创新必须坚守马克思主义魂脉和中华优秀传统文化根脉。",
        [
            [("魂脉：", BLUE, True), ("马克思主义是党的指导思想，是解决中国问题的科学世界观和方法论。", BLACK, False)],
            [("根脉：", BLUE, True), ("中华优秀传统文化源远流长、博大精深，是中华民族的突出优势和站稳脚跟的根基。", BLACK, False)],
            [("结合：", BLUE, True), ("要在把握高度契合性的基础上，更加自觉坚持“两个结合”。", RED, True)],
            [("创新：", BLUE, True), ("用马克思主义激活传统文化，把中华民族精神和智慧注入马克思主义，形成新的理论优势。", BLACK, False)],
        ],
    )

    add_answer_block(
        doc,
        "4. 中国式现代化的特征和意义",
        "中国式现代化既有各国现代化的共同特征，更有基于国情的中国特色。",
        [
            [("五个特征：", BLUE, True), ("人口规模巨大、全体人民共同富裕、物质文明和精神文明相协调、人与自然和谐共生、走和平发展道路。", BLACK, False)],
            [("中国特色：", BLUE, True), ("它是中国共产党领导的社会主义现代化，是实现中华民族伟大复兴的光明大道。", RED, True)],
            [("规律意义：", BLUE, True), ("符合社会主义建设规律和人类社会发展规律。", BLACK, False)],
            [("世界意义：", BLUE, True), ("为人类实现现代化提供了全新选择。", BLACK, False)],
        ],
    )

    add_answer_block(
        doc,
        "5. 中国式现代化为什么离不开党的领导",
        "中国式现代化是中国共产党领导的社会主义现代化，党的领导是管总、管根本的。",
        [
            [("决定性质：", BLUE, True), ("党的性质宗旨、初心使命、信仰信念和政策主张，决定中国式现代化是社会主义现代化。", BLACK, False)],
            [("行稳致远：", BLUE, True), ("党把远大理想和阶段性目标统一起来，一代一代接续推进。", BLACK, False)],
            [("激发动能：", BLUE, True), ("党勇于改革创新，破除体制机制弊端，为现代化注入不竭动力。", BLACK, False)],
            [("凝聚力量：", BLUE, True), ("党依靠人民、尊重人民创造精神，汇集全体人民智慧和力量。", RED, True)],
        ],
    )

    add_answer_block(
        doc,
        "6. 新发展理念的内涵",
        "创新、协调、绿色、开放、共享的发展理念，管全局、管根本、管长远。",
        [
            [("创新：", BLUE, True), ("解决发展动力问题。", BLACK, False)],
            [("协调：", BLUE, True), ("解决发展不平衡问题，尤其是区域、城乡等关系。", BLACK, False)],
            [("绿色：", BLUE, True), ("解决人与自然和谐问题，回应生态环境和人民生活需求。", BLACK, False)],
            [("开放：", BLUE, True), ("解决发展内外联动问题，用好国际国内两个市场、两种资源。", BLACK, False)],
            [("共享：", BLUE, True), ("解决社会公平正义问题，让发展成果更多更公平惠及全体人民。", RED, True)],
        ],
    )

    add_answer_block(
        doc,
        "7. 为什么要坚持调查研究",
        "调查研究是谋事之基、成事之道，是了解实际、解决问题的基本功。",
        [
            [("决策基础：", BLUE, True), ("科学决策需要大量客观、真实、有效的信息。", BLACK, False)],
            [("问题导向：", BLUE, True), ("发现问题、找准问题是解决问题的前提。", BLACK, False)],
            [("实效标准：", BLUE, True), ("关键看调研成果能不能转化为解决问题的办法。", RED, True)],
            [("群众路线：", BLUE, True), ("放下架子、扑下身子、接地气、通下情，把群众意见和基层经验总结出来。", BLACK, False)],
        ],
    )

    add_answer_block(
        doc,
        "8. 为什么说江山就是人民、人民就是江山",
        "中国共产党来自人民、依靠人民，一切奋斗都是为了人民，守江山守的是人民的心。",
        [
            [("物质财富：", BLUE, True), ("人民群众是社会物质财富的创造者。", BLACK, False)],
            [("精神财富：", BLUE, True), ("人民群众是社会精神财富的创造者。", BLACK, False)],
            [("社会变革：", BLUE, True), ("人民群众是社会变革的决定力量。", BLACK, False)],
            [("历史逻辑：", BLUE, True), ("人民是党的力量源泉，是党执政最牢固的根基。", BLACK, False)],
            [("实践逻辑：", BLUE, True), ("人民是党战胜风险挑战的保证，是民族复兴的动力。", RED, True)],
        ],
    )

    add_answer_block(
        doc,
        "9. 为什么说绿水青山就是金山银山",
        "绿水青山就是金山银山，是推进现代化建设和生态文明建设的重要原则。",
        [
            [("生产力：", BLUE, True), ("保护生态环境就是保护生产力，生态环境为生产力发展提供自然要素。", BLACK, False)],
            [("发展力：", BLUE, True), ("改善生态环境就是发展生产力，是发展方式转变和产业结构转型的要求。", BLACK, False)],
            [("民生：", BLUE, True), ("保护生态环境就是改善民生，让人民共享自然之美、生命之美、生活之美。", RED, True)],
            [("自然资本：", BLUE, True), ("保护生态环境就是保护自然价值和增值自然资本，能够创造综合效益、促进可持续发展。", BLACK, False)],
        ],
    )

    LOCAL_OUT.parent.mkdir(parents=True, exist_ok=True)
    doc.save(LOCAL_OUT)
    doc.save(OUT)
    print(OUT)


if __name__ == "__main__":
    build()
