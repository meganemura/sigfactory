# Learning pages

Sora and Haru explore sigfactory in fifteen chats and six case studies. Mina and Haru start from scratch in two independent courses. RBS Basics assumes a little Ruby. Lean Basics needs only a browser.
An article in plain prose, `for-rbs-users.md`, is for someone who already uses RBS and its tools.
They are at https://meganemura.github.io/sigfactory/learn/ in English, drawn in blue, and at https://meganemura.github.io/sigfactory/learn/ja/ in Japanese, drawn in green.

| Chats | What the reader learns |
| --- | --- |
| 1 | How a missing order affects a method call, and which chats to read |
| 2 and 3 | What a type is, and how to read RBS |
| 4 and 5 | How to add sigfactory to an app, and how to let it check more |
| 6 to 9 | Where a type comes from |
| 10 to 12 | What a proof is, how to read a Lean theorem, and what sigfactory proves |
| 13 and 14 | How far sigfactory is, and where it goes next |
| 15 | How an agent writes a promise and a check closes a leak |
| RBS Basics, 1 to 8 | Signatures, Steep, optional values and blocks, top and bottom, interfaces, self, tuples and records |
| Lean Basics, 1 to 6 | Evaluation, functions, claims, rewriting, cases and induction |
| RBS × Lean, 1 to 3 | Reuse a branch theorem, weaken its premises and inspect axioms in the Badge example in examples/proofs.lean |
| sigfactory cases, 1 to 6 | Contracts, withdrawal, Ruby checks, forwarding, user code and assumptions |

`en/` and `ja/` hold the sources, one Markdown file per chat with the same name in both, in the form that [dialogue](https://github.com/meganemura/dialogue) reads.
The file names have no number: `dialogue.json` gives the order, so a new chat in the middle changes no address.
`examples/chats.lean` holds the Lean code that chats 10 to 12 show, and `examples/proofs.lean` the code of the sigfactory case studies. A reader can open each in a browser, and CI runs Lean on both.
`docs/learn/build.sh FOLDER` builds both languages, and the Pages workflow runs it. It needs Node 22.18 or later and Ruby 4.1 for the shared navigation.

## Write

- Start from zero. Explain each word before you use it, and say a theorem in plain words before you show its symbols.
- Let readers start at any chat. When an example returns, have the speakers recall what the code does and connect each new name to the value it refers to.
- Link every numbered chat reference to its Markdown file and put the topic in parentheses inside the link. Spell out each chat in a range.
- Change both languages in the same commit. Each one is written for its own reader, so a line need not match the other word for word, but it must claim the same.
- Copy output from a real run: of the fixture shop, of Steep on the few lines a chat shows, or of Lean. Where a line is shortened, say so in the chat.
- The sigfactory case studies show small copies of the models under `verification/`. When a real theorem changes what it says, change its copy and the chats. Say in each chat what Lean proves, about which model, and what tests or trust carry instead.
- Keep both Basics courses independent of Rails, sigfactory and the main series. Use Mina as the learner. Introduce a small problem, let readers predict an answer, then show how to check it. Run the Lean blocks on each page in order in a fresh file.
- Say what is not done or not proved as clearly as what is. Name the switch when a result needs one that is off by default.
- Numbers stay in chat 13 (`how-far.md`) and in the article, with the date and the commit they were measured at. Take them from an official run (see [metrics](../metrics.md)), and link to the project's page for newer ones.
- The pages describe `main`. Chat 4 (`your-app.md`) and the article name the released version and say that it differs: change both when a release goes out.
- Chat 14 (`the-road.md`) says what comes next as of a date. Read it again when [the goals](../goals.md) change or a step of it is done.
- Keep a bubble shorter than a phone's screen.
- Put explanations in Haru’s replies. Avoid standalone notes and big slides. Keep titles free of commas.
- Write the index as alternating speaker paragraphs in each README, using the names in dialogue.json.
- Each speaker sends stickers of their own, so a reader sees who speaks: Sora and Mina use the ruby set, and Haru uses the foreman (`stickers` in `dialogue.json`). Use one where a person would send it, and at most a few in a chat.
- Open each chat with a `::: summary` card that says in two or three short sentences what it covers.
- In a Japanese chat, put the English word after a term of sigfactory's own where the chat first uses it, such as 契約(contract). The reader meets the English word in the commands, the code, and the other docs.
- In Japanese, call the sample app Shop アプリ, and a model of a Lean proof 模型(model), since モデル is a Rails model there.

## Write about other tools

The article speaks of tools that other people make, and stands on their work.

- Check each statement about a tool against its current documents or source, or run it. Name the version at the end of the article, and check again before you change a statement.
- Say first what a tool gives its users. Say where it suits a reader better than sigfactory does.
- Do not write a table or an example that has a winner. Show what sigfactory does, and what it costs.
- Keep what sigfactory cannot do yet ahead of its goals, and call a goal a goal.

## Review

Before a chat goes out, let people who are not its writer read it, and fix what stopped them.
Ask for at least one reader who is new to the subject and one who knows it well.
A new reader finds the word that nobody explained. An expert finds the sentence that claims too much.
