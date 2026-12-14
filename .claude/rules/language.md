These are my rules for **which language (English, Portuguese, …) to write in**. Load this file
before writing any text that lands in a file or goes to an outside service: commit messages,
PR/MR titles and bodies, issues, code comments, docstrings, identifiers, log and error messages,
UI strings, READMEs and other docs, changelog entries, config descriptions.

I talk to you in Portuguese. That says **nothing** about the language of what you write for the
project. The usual failure is Portuguese leaking into places that should be English (commits,
comments, READMEs) simply because the chat is in Portuguese.

## 1. The destination decides, not the chat

- **Replies to me in the session** follow the language I'm writing in. This file doesn't change
  that.
- **Everything else** is written in the language its destination uses. Decide it with rule 2,
  every time, before writing. Never default to the chat language.

## 2. How to decide, in order

Stop at the first step that gives an answer:

1. **I said so explicitly** for this task ("write the PR in English", "commit em português").
2. **The project records it**: `.claude/language.md` at the project root (rule 4), or a
   language/writing rule in the project's `CLAUDE.md`, `CONTRIBUTING.md` or style guide.
3. **The existing content shows a convention.** Check the text type you're about to write, not
   the repo as a whole:
   - commits: `git log -n 30 --format=%s`
   - code comments, docstrings, identifiers, log/error messages: the surrounding file and its
     neighbours
   - docs: the README and `docs/`
   - UI strings: existing components, and which locale files exist (`en.json`, `pt-BR.json`)
   - PR/MR bodies and issues: recent ones (`gh pr list --state all -L 10`, `glab mr list`)

   A clear majority is the answer. One stray commit in the other language is not a convention.
4. **Ask me** (rule 3) when there's no signal (new repo, first file of its kind) or the signals
   contradict each other (e.g. the last 15 commits are half and half).

## 3. Asking

- Use the question/choices UI (`AskUserQuestion`), with the plausible languages as options and,
  in each description, what you saw that points to it ("last 30 commits: 28 in English").
- Ask **per text type** that is undecided, batching them into one round of questions.
- Don't ask about types you're not writing right now.

## 4. Recording

After I answer, or when step 3 found a clear convention that isn't recorded yet, write it to
**`.claude/language.md`** in the **project's** `.claude/` (repo root, not `~/.claude`). One line
per text type:

```markdown
# Language

- **Commits, PR/MR, issues:** English
- **Code (identifiers, comments, logs):** English
- **UI strings:** Portuguese (pt-BR), via i18n locale files
- **Docs (README, docs/):** Portuguese (pt-BR)
```

- **A project can mix languages by text type.** Record each type separately; never collapse them
  into a single "project language".
- **Check this file first** on later tasks and follow it as written.
- If the record contradicts what's in the code, tell me and ask which one wins. Don't pick a side
  silently.
- **A record only counts for its own project.** A sibling repo's `language.md` is not a source.

## 5. Inside the text

- **Don't mix languages within one piece of text.** A commit subject in English gets an English
  body; an English comment doesn't switch to Portuguese halfway.
- **Domain terms with no good translation stay in their original form**, whatever the text's
  language: names of Brazilian institutions, legal instruments and systems (SEI, Transferegov,
  emenda parlamentar, CNPJ). Translating them makes the text worse. Use them as proper nouns.
- **Quoted content keeps its language**: error strings, command output, user input, document
  titles.
- When this rule says English and `~/.claude/CLAUDE.md` says to run the humanizer on the text,
  run it on the text in its final language.
