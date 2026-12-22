import Testing
@testable import NinaCore

// The blocks of an Ask Nina answer: what the chat draws for each part of the Markdown.

@Suite("Ask Nina: answer blocks")
struct AIMarkdownTests {
    @Test func headingsParagraphsAndLists() {
        let text = """
        ## Your week

        You logged **6 of 7 days**.
        That's steady.

        - Protein: 148 g
          a bit under the goal
        - Fiber: 27 g
          * oats help
        1. Breakfast
        2) Lunch
        ---
        > Weight moves slowly.
        """
        #expect(AIMarkdown.blocks(text) == [
            .heading(level: 2, text: "Your week"),
            .paragraph("You logged **6 of 7 days**.\nThat's steady."),
            .bullet("Protein: 148 g\na bit under the goal", level: 0),
            .bullet("Fiber: 27 g", level: 0),
            .bullet("oats help", level: 1),
            .numbered(1, "Breakfast", level: 0),
            .numbered(2, "Lunch", level: 0),
            .rule,
            .quote("Weight moves slowly."),
        ])
    }

    @Test func tablesAndCode() {
        let text = """
        Here are the days:
        | Day | kcal |
        |-----|-----:|
        | Mon | 2,310 |
        | Tue | 2,180 |
        Done.
        ```
        let x = 1
        ```
        """
        #expect(AIMarkdown.blocks(text) == [
            .paragraph("Here are the days:"),
            .table([["Day", "kcal"], ["Mon", "2,310"], ["Tue", "2,180"]]),
            .paragraph("Done."),
            .code("let x = 1"),
        ])
    }

    @Test func halfStreamedTextStillReads() {
        #expect(AIMarkdown.blocks("Some text\n```\nlet a") == [.paragraph("Some text"), .code("let a")])
        #expect(AIMarkdown.blocks("| A | B |\n|---") == [.table([["A", "B"]])])
        #expect(AIMarkdown.blocks("") == [])
        #expect(AIMarkdown.blocks("#hashtag and 3.5 kg") == [.paragraph("#hashtag and 3.5 kg")])
        #expect(AIMarkdown.blocks("**Bold** start") == [.paragraph("**Bold** start")])
    }
}
