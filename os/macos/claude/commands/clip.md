---
description: Copy the last drafted message to the clipboard as plain text, no markdown, with a preview
argument-hint: "[optional: what to copy, or tweaks e.g. 'shorter' / 'just the summary']"
allowed-tools: Bash(pbcopy:*), Bash(pbpaste:*), Bash(wc:*), Write, Read
---

Copy content to the macOS clipboard as **plain text**, with all markdown syntax stripped, so it can be pasted into email, Slack, Teams, Jira, or a text field without stray formatting characters.

Note: this exists because the built-in `/copy` copies raw markdown. Never delegate to it or suggest it as an alternative here.

## What to copy

`$ARGUMENTS`

- If the argument names a specific thing (a file, a section, "the summary", "the second option"), copy that.
- If the argument is a tweak ("shorter", "more formal", "drop the greeting"), apply it to the target below.
- If there is no argument, copy the **most recent message or draft you produced in this conversation** that is clearly meant for a human recipient (an email, Slack/Teams message, PR description, status update, comment, summary).
- Copy the draft **in full**, as one continuous piece. Do not treat an embedded code block, yaml snippet, table, or quoted section as a separate candidate and do not copy just that fragment. Fenced blocks inside a draft are part of the draft.
- Do exclude the conversational scaffolding wrapped around the draft: "Here's a draft:", "ready to copy:", "let me know what you think", tool-call narration, `---` separators used to delimit the draft, and any follow-up offer after the draft ends.
- If it is genuinely ambiguous which of two drafts is meant, ask one short question instead of guessing.

## Plain-text conversion rules

Preserve the wording exactly. This is a formatting conversion, not a rewrite or a summarization. Do not add a subject line, greeting, sign-off, or commentary that was not in the draft.

Strip or convert:

- `**bold**`, `__bold__`, `*italic*`, `_italic_`, `~~strike~~` -> plain words, no markers
- Backticks and code fences -> keep the code/identifier text, drop the backticks and the language tag. Keep the code block's own line breaks and indentation.
- `#` headings -> plain line of text (keep it on its own line; add a blank line after if the source had one)
- `>` blockquote markers -> plain lines
- `[text](url)` -> `text (url)`; a bare autolink `<url>` -> `url`. A URL that is already bare stays as is.
- `---` / `***` horizontal rules -> remove the line entirely
- Markdown tables -> readable plain text. Prefer `Label: value` lines per row, or a `Key - value` list. Only keep an aligned columnar layout if the table is genuinely tabular and narrow, and if so use spaces, never pipes.
- HTML tags -> remove, keeping inner text

Keep:

- Line breaks and paragraph breaks as in the draft
- List structure, using a plain `- ` for bullets and `1. ` for numbered items, with two-space indents for nesting
- Emoji only if they were in the draft

Also: no em dashes and no `--` in the output. If the draft has one, replace it with a comma, colon, semicolon, parentheses, or a sentence break, whichever reads naturally.

## How to copy it

Do not pipe the text through `echo` or a heredoc: quoting and escaping will mangle apostrophes, quotes, `$`, and backticks.

1. `Write` the converted plain text to a scratch file, e.g. `<scratchpad>/clip.txt` (use the session scratchpad directory if one is available, otherwise `~/.claude/cache/clip.txt`). Write only the message content, with no trailing commentary.
2. Run `pbcopy < <that file>`.
3. Confirm with `pbpaste | wc -c` so the copy is verified, not assumed.

## What to report back

Always show a preview, so the exact clipboard contents can be checked at a glance:

1. One line confirming it is on the clipboard, with the character count.
2. The full converted text, wrapped in a plain ``` fence. The fence is a display container only and is not part of what was copied. Showing it fenced is what makes the preview useful: it renders unformatted in the terminal, so it looks the way it will paste.
3. Only if relevant, one line on notable conversion decisions, e.g. "flattened the table to `Label: value` lines" or "replaced two em dashes with commas".

Keep everything outside the fence to those few lines. No recap of what the message says.
