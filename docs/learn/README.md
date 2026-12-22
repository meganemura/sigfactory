# Learning pages

Eight chats between two people, for someone who has written a little Rails.
Chats 1 to 3 are a tutorial: what sigfactory finds, how to add it to an app, and how to let it check more.
Chats 4 to 8 explain how it works: where a type comes from, what is proved, and how far it is.
They are at https://meganemura.github.io/sigfactory/learn/ in English, drawn in blue, and at https://meganemura.github.io/sigfactory/learn/ja/ in Japanese, drawn in green.

`en/` and `ja/` hold the sources, one Markdown file per chat with the same name in both, in the form that [dialogue](https://github.com/meganemura/dialogue) reads.
`docs/learn/build.sh FOLDER` builds both, and the Pages workflow runs it. It needs Node 22.18 or later.

## Write

- Change both languages in the same commit. Each one is written for its own reader, so a line need not match the other word for word, but it must claim the same.
- Copy output from a real run on the fixture shop. Where a line is shortened, say so in the chat.
- Say what is not done or not proved as clearly as what is.
- Numbers stay in the last chat, with the date and the commit they were measured at. Take them from an official run (see [metrics](../metrics.md)), and link to the project's page for newer ones.
- Keep a bubble shorter than a phone's screen.
- Keep a Japanese big slide to one line of at most nine characters, which fits a phone 360 pixels wide, and use no comma in it or in a title.
- Open each chat with a `::: summary` card that says in two or three short sentences what it covers.
- In a Japanese chat, put the English word after a term of sigfactory's own where the chat first uses it, such as 契約(contract). The reader meets the English word in the commands, the code, and the other docs.
- Call the sample app Shop アプリ in Japanese.
