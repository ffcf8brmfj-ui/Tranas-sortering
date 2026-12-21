# Äventyrsakademin – kvalitetskontroll 2026-12-21

## Status
**Supplemental question bank: structurally validated, still a draft for teacher review.** The current `index.html` loads this JSON and appends its blocks to the main question bank. Deployment and end-to-end browser behavior still need verification.

## Supplemental bank inventory
- 10 subjects.
- 15 blocks per subject.
- 150 questions per subject: 75 practice questions and 75 diagnostic questions.
- 1,500 questions total.
- 50 questions per grade in each subject for grades 3, 5 and 6.

## Automated checks after latest edits
- All 1,500 questions have four distinct answer options.
- The answer field matches the option at correctIndex for all 1,500 questions.
- All questions have explanations.
- No exact repeated question texts within a subject, except the intentionally mirrored grade-3/grade-5 mathematics texts.
- History: no remaining same-grade duplicates detected by the combined answer/options/explanation signature after replacing 60 context-only variants with distinct questions.
- Mathematics: the 50 grade-3 questions and 50 grade-5 questions in the supplemental bank now match exactly in question text, answer, options, correctIndex and explanation. IDs and grade metadata remain separate so progress can be stored independently.

## Changes committed
- `f2a851c`: normalized supplemental mathematics question text across grades.
- `fc79e38`: corrected the three practice-question answer keys for the period before writing.
- `c55652d`: corrected remaining diagnostic answer keys for the coin and prehistory questions and filled seven missing explanations.
- `26dbdc8`: diversified 60 supplemental religion questions across grades 3, 5 and 6.
- `e57f5be`: replaced 20 repeated supplemental biology questions in two blocks.
- `d6f6dd2`: replaced 60 repetitive history question variants in the supplemental bank with distinct questions.

## Religion follow-up
- Replaced 60 repetitive supplemental religion questions across grades 3, 5 and 6 with questions about places of worship, sacred texts, holidays, religious practices, traditions, religious diversity, and comparative religion.
- The supplemental religion set now has 50 unique question texts per grade and 30 distinct answer/options/explanation groups per grade (the 10 foundational concepts are intentionally revisited across the first three blocks).
- Automated validation found zero invalid answer indexes, repeated options, or missing explanations in the supplemental religion set.

## Additional fixes from the 2026-12-21 review
- Corrected mirrored answer-key errors in biology (plant needs, heart, habitat), physics (shadow), and chemistry (gas at room temperature, mixtures, and safe handling of unknown substances). Standardized an ambiguous Swedish verb question so it tests a present-tense action.

- Corrected obvious answer-key errors in Swedish and English, including the adjective example, the definition of a story's main character, digital source evaluation, summarizing a text, English present/past tense, present perfect, and opinion versus fact.
- Replaced non-text explanation values and missing explanations in both banks. All 4,054 main-bank questions and all 1,500 supplemental questions now have text explanations.
- Final structural validation after these edits found no missing explanations or invalid answer keys. All questions have four distinct options, and each correctIndex points to the stated answer.

## Biology follow-up
- Replaced 20 repetitive supplemental biology questions in one grade-3 block and one grade-5 block with varied questions about ecosystems, animal groups, the lungs and skeleton, blood cells, vaccines, enzymes, tissues, joints, and kidneys.
- The edited questions pass structural validation. This is a partial cleanup: repeated concepts remain in other grade-3 and grade-5 biology blocks and should be addressed before biology is marked complete.

## Main-bank history follow-up (latest)
- Rewrote 47 practice questions in history blocks 1–10 in the previous pass, then replaced 92 template/repetition-heavy practice questions in blocks 11–22 with subject-specific questions on sources, archaeology, farming, trade, causes and consequences, revolution, reformation, social structure, historical interpretation, and societal change.
- Full main-bank structural check after the latest edits: 4,054 questions; zero missing explanations; zero invalid answer keys/options; no exact duplicate practice-question stems within any history block.
- This is a question-quality pass, not a complete expert fact-check. Diagnostic questions and blocks 23–24 still need further review, along with historical accuracy and Lgr22 alignment.

## Geography follow-up (latest)
- Replaced 72 repetitive/template-style practice questions in geography blocks 2–6, 9, 11, 14–17, 19 and 21 with varied questions about compass directions, map legends, latitude/longitude, migration, vulnerability to hazards, natural resources, natural cycles, population density, urbanization and landforms.
- Full-bank structural check remains: 4,054 questions; zero missing explanations and zero invalid answer keys/options. Exact repeated practice stems within history blocks: 0; within geography blocks: 0.
- Geography review is partial. Continue with the remaining blocks, then inspect diagnostic questions and factual accuracy.

## Remaining blockers
1. The supplemental bank is loaded by the app source via `fetch('./question-bank-supplemental-draft-v1.json?rev=1`) and merged into each matching subject. Confirm deployment finishes successfully and test the actual exercise/diagnostic flow in a browser.
2. Automated structure checks do not prove every historical fact, distractor, or explanation is accurate. Human subject review is still required.
3. Continue reviewing history diagnostic questions and blocks 23–24, then move to geography. Review the main bank for conceptual near-duplicates across blocks, not just exact repeated wording.
4. No real iPhone/Safari end-to-end test has been completed in this review.

## Recommendation
Continue by reviewing the remaining history content in the main bank, then check the next subject in sequence. Do not mark the app or the whole bank as fully ready for classroom assessment until the bank is integrated, fact-reviewed, and tested in the actual app.

## Cross-subject duplicate audit (2026-12-21 follow-up)
- A broader scan confirmed that the audit is not complete. Exact repeated practice-question wording exists across blocks in multiple subjects; additionally, some questions are near-duplicates created by changing only the prompt wrapper while keeping the same definition, answer and explanation.
- First targeted cleanup committed to the main bank: replaced 17 template-like mathematics practice items in blocks 18, 19, 20 and 22 with varied proportional-reasoning, prime-number, equation-solving and mean-value questions.
- Revalidated the entire main bank after those edits: all questions still have question/answer/explanation text, four distinct options, and a correctIndex that points to the stated answer. No structural errors were found.
- Mathematics mirror requirement remains in force: do not remove intended grade-3/grade-5 shared questions. This pass did not alter diagnostic mirrors.
- Remaining work: near-duplicate/template-pattern cleanup in mathematics and the other subjects, then a separate semantic overlap review between subjects (especially biology/religion), plus factual/Lgr22 checks and deployment/browser verification. Do not mark the full audit complete yet.

## Swedish and English template cleanup (2026-12-21)
- Replaced 23 repetitive Swedish practice items across reading comprehension, nouns, punctuation and pronouns/verb tenses with context-based questions.
- Replaced 22 repetitive English practice items across vocabulary, prepositions, colours, days/time expressions and polite requests with contextual vocabulary and sentence-use questions.
- Full main-bank structural validation after these changes: no missing question/answer/explanation text, no malformed four-option sets, and no correctIndex/answer mismatches.
- These are targeted cleanups, not a full semantic or subject-expert review. Continue the same focused pass through SO/NO subjects, then re-scan near-duplicates and validate the deployed app.

## Continued subject-by-subject cleanup (2026-12-21)
- Replaced 10 repetitive practice questions in religion block 2 with varied application questions about religious practice, rituals, diversity within religions, holidays and respectful discussion.
- Across the latest focused passes, 17 mathematics, 23 Swedish, 22 English and 10 religion practice items have been rewritten (72 total). This count excludes the earlier history/geography rewrites noted above.
- Full main-bank structural validation after the religion edits: zero missing question/answer/explanation text, zero malformed option sets, and zero correctIndex/answer mismatches.
- Latest edits are committed. GitHub Pages deployment is queued for the latest repository state; wait for a successful run before claiming these latest changes are live.

