import XCTest
@testable import Hermes

final class MarkdownParserTests: XCTestCase {
    // MARK: - Block tests

    func test_headingLevels() {
        let src = """
        # H1
        ## H2
        ### H3
        """
        let blocks = MarkdownParser.parse(src)
        XCTAssertEqual(blocks.count, 3)
        if case .heading(let lvl1, _) = blocks[0] { XCTAssertEqual(lvl1, 1) } else { XCTFail() }
        if case .heading(let lvl2, _) = blocks[1] { XCTAssertEqual(lvl2, 2) } else { XCTFail() }
        if case .heading(let lvl3, _) = blocks[2] { XCTAssertEqual(lvl3, 3) } else { XCTFail() }
    }

    func test_paragraph_collapsesBlankLines() {
        let blocks = MarkdownParser.parse("Hello\n\nWorld")
        XCTAssertEqual(blocks.count, 2)
        if case .paragraph(let inlines1) = blocks[0] {
            XCTAssertEqual(inlines1.first.map { if case .text(let s) = $0 { return s } else { return "" } }, "Hello")
        } else { XCTFail() }
        if case .paragraph(let inlines2) = blocks[1] {
            XCTAssertEqual(inlines2.first.map { if case .text(let s) = $0 { return s } else { return "" } }, "World")
        } else { XCTFail() }
    }

    func test_codeBlock_withLanguage() {
        let src = """
        ```swift
        let x = 1
        print(x)
        ```
        """
        let blocks = MarkdownParser.parse(src)
        XCTAssertEqual(blocks.count, 1)
        if case .codeBlock(let lang, let code, let partial) = blocks[0] {
            XCTAssertEqual(lang, "swift")
            XCTAssertEqual(code, "let x = 1\nprint(x)")
            XCTAssertFalse(partial)
        } else { XCTFail() }
    }

    func test_codeBlock_partialWhenUnclosed() {
        let src = """
        ```python
        def hello():
            print("hi")
        """
        let blocks = MarkdownParser.parse(src)
        XCTAssertEqual(blocks.count, 1)
        if case .codeBlock(let lang, _, let partial) = blocks[0] {
            XCTAssertEqual(lang, "python")
            XCTAssertTrue(partial, "unclosed fence must be flagged partial")
        } else { XCTFail() }
    }

    func test_blockquote() {
        let blocks = MarkdownParser.parse("> Hello\n> World")
        XCTAssertEqual(blocks.count, 1)
        if case .blockquote(let inner) = blocks[0] {
            XCTAssertEqual(inner.count, 2)
        } else { XCTFail() }
    }

    func test_unorderedList() {
        let blocks = MarkdownParser.parse("- one\n- two\n- three")
        XCTAssertEqual(blocks.count, 1)
        if case .list(let ordered, let items) = blocks[0] {
            XCTAssertFalse(ordered)
            XCTAssertEqual(items.count, 3)
        } else { XCTFail() }
    }

    func test_orderedList() {
        let blocks = MarkdownParser.parse("1. first\n2. second")
        XCTAssertEqual(blocks.count, 1)
        if case .list(let ordered, let items) = blocks[0] {
            XCTAssertTrue(ordered)
            XCTAssertEqual(items.count, 2)
        } else { XCTFail() }
    }

    func test_hr() {
        for sym in ["---", "***", "___"] {
            let blocks = MarkdownParser.parse(sym)
            XCTAssertEqual(blocks.count, 1, "HR \(sym)")
            if case .hr = blocks[0] {} else { XCTFail("expected HR for \(sym)") }
        }
    }

    // MARK: - Inline tests

    func test_boldDoubleStar() {
        let inlines = MarkdownParser.parseInlines("Hello **world**!")
        XCTAssertEqual(inlines.count, 3)
        if case .bold(let inner) = inlines[1], case .text("world") = inner.first {
        } else { XCTFail() }
    }

    func test_italicSingleStar() {
        let inlines = MarkdownParser.parseInlines("Hello *world*!")
        XCTAssertEqual(inlines.count, 3)
        if case .italic(let inner) = inlines[1], case .text("world") = inner.first {
        } else { XCTFail() }
    }

    func test_strikeDoubleTilde() {
        let inlines = MarkdownParser.parseInlines("Old ~~deprecated~~ text")
        XCTAssertEqual(inlines.count, 3)
        if case .strike(let inner) = inlines[1], case .text("deprecated") = inner.first {
        } else { XCTFail() }
    }

    func test_italicDoesNotConsumeDoubleStarBoundary() {
        let inlines = MarkdownParser.parseInlines("Broken **bold* boundary")
        XCTAssertFalse(inlines.contains(where: {
            if case .italic = $0 { return true }
            return false
        }))
    }

    func test_inlineCode() {
        let inlines = MarkdownParser.parseInlines("Use `let` to declare")
        XCTAssertEqual(inlines.count, 3)
        if case .inlineCode(let s) = inlines[1] { XCTAssertEqual(s, "let") } else { XCTFail() }
    }

    func test_inlineMathDollarDelimiter() {
        let inlines = MarkdownParser.parseInlines("高斯积分 $e^{-x^2}$ 很重要")
        XCTAssertTrue(inlines.contains(where: {
            if case .math(let source) = $0 { return source == "e^{-x^2}" }
            return false
        }))
    }

    func test_displayMathBlock() {
        let blocks = MarkdownParser.parse("$$\\int_{-\\infty}^{+\\infty} e^{-x^2} dx = \\sqrt{\\pi}$$")
        XCTAssertEqual(blocks.count, 1)
        if case .mathBlock(let source) = blocks[0] {
            XCTAssertTrue(source.contains("\\int"))
        } else {
            XCTFail("expected display math block")
        }
    }

    func test_bareEquationLineBecomesMathBlock() {
        let source = "概率密度如下：\np(x) = 1/√(2π)^n · exp(-½ xᵀΣ⁻¹x)\n这在统计中常见。"
        let blocks = MarkdownParser.parse(source)
        XCTAssertEqual(blocks.count, 3)
        if case .mathBlock(let formula) = blocks[1] {
            XCTAssertTrue(formula.hasPrefix("p(x)"))
        } else {
            XCTFail("expected high-confidence bare equation to become math")
        }
    }

    func test_proseWithEqualsIsNotBareMath() {
        let blocks = MarkdownParser.parse("结论是 x = 1，这只是普通中文说明。")
        XCTAssertEqual(blocks.count, 1)
        if case .paragraph = blocks[0] {} else { XCTFail("Chinese prose must stay a paragraph") }
    }

    func test_linkText() {
        let inlines = MarkdownParser.parseInlines("Click [here](https://example.com)")
        XCTAssertTrue(inlines.contains(where: {
            if case .link(let t, let u) = $0 { return t == "here" && u == "https://example.com" }
            return false
        }))
    }

    func test_image() {
        let inlines = MarkdownParser.parseInlines(#"![alt](https://x/a.png)"#)
        XCTAssertTrue(inlines.contains(where: {
            if case .image(let a, let u) = $0 { return a == "alt" && u == "https://x/a.png" }
            return false
        }))
    }

    func test_fileDetectedByExtension() {
        let inlines = MarkdownParser.parseInlines(#"[report](https://x/r.pdf)"#)
        XCTAssertTrue(inlines.contains(where: {
            if case .file(let l, let u) = $0 { return l == "report" && u == "https://x/r.pdf" }
            return false
        }))
    }

    func test_citationBracket() {
        let inlines = MarkdownParser.parseInlines("See [1] for details")
        XCTAssertTrue(inlines.contains(where: {
            if case .citation(let n) = $0 { return n == 1 }
            return false
        }))
    }

    func test_stripEmptyWrappingIsLeftAsText() {
        // **** has no inner content → emit raw
        let inlines = MarkdownParser.parseInlines("****")
        // Expect a single text span since the parser couldn't find inner content.
        XCTAssertTrue(inlines.contains(where: {
            if case .text(let s) = $0 { return s.contains("*") }
            return false
        }))
    }

    // MARK: - Integration

    func test_mixedBlocks() {
        let src = """
        # Title

        Intro paragraph with **bold**.

        - item one
        - item two

        ```swift
        let x = 1
        ```

        > quote
        """
        let blocks = MarkdownParser.parse(src)
        // Heading, paragraph, list, codeBlock, blockquote = 5
        XCTAssertGreaterThanOrEqual(blocks.count, 5)
    }

    func test_partialFenceStreamingIncrement() {
        let streaming1 = MarkdownParser.parse("Hello\n\n```swift\nlet x =")
        let streaming2 = MarkdownParser.parse("Hello\n\n```swift\nlet x = 1\n```")
        XCTAssertEqual(streaming1.count, 2)
        XCTAssertEqual(streaming2.count, 2)
        if case .codeBlock(_, _, let partial1) = streaming1[1] { XCTAssertTrue(partial1) }
        if case .codeBlock(_, _, let partial2) = streaming2[1] { XCTAssertFalse(partial2) }
    }
}
