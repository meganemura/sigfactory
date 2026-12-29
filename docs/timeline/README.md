# Japanese development timeline

The dashboard builds ja/timeline/ from posts.tsv. Use the dashboard and Learn
commands in .github/workflows/pages.yml, then open ja/ and follow タイムライン.
Check 360px and desktop layouts, the topic selector, and every new source.

Append one line per story, oldest first. Five tab-separated fields:

1. Main commit time in Japan (YYYY-MM-DDTHH:MM), or the journal date (YYYY-MM-DD).
2. pull/N for a merged PR, commit/FULL_SHA for a direct commit, or journal
   for the matching docs/research/YYYY-MM/DD.md. One entry per source.
3. Topic, e.g. 新しい取り組み, 改善, 検証, 突破口, 発見, 読みもの or お知らせ.
4. Short conversational headline.
5. Plain text body, without markup, tabs or line breaks.

Read the actual changes and the research journal. As the friendly factory
manager, explain a concrete problem, the clue and why it helps. Cover new
experiments and their motivation even before results arrive. Follow up when
evidence changes. Keep trials, model proofs, derived signatures, agent-written
types and shipped features distinct. Avoid private material. Use only official
targets measurements with their date and revision for quantitative claims.
