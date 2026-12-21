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
- `fc79e38`: corrected three wrong answer keys for the question about the period before writing in the main teacher-review bank.
- `d6f6dd2`: replaced 60 repetitive history question variants in the supplemental bank with distinct questions.

## Remaining blockers
1. The supplemental bank is loaded by the app source via `fetch('./question-bank-supplemental-draft-v1.json?rev=1')` and merged into each matching subject. Confirm the deployment finishes successfully and test the actual exercise/diagnostic flow in a browser.
2. Automated structure checks do not prove every historical fact, distractor, or explanation is accurate. Human subject review is still required.
3. The older main teacher-review bank still contains many near-duplicate/template-style history questions. Three repeated wrong answer keys were corrected, but that larger history section has not been fully rewritten or fact-checked.
4. No real iPhone/Safari end-to-end test has been completed in this review.

## Recommendation
Continue by reviewing the remaining history content in the main bank, then check the next subject in sequence. Do not mark the app or the whole bank as fully ready for classroom assessment until the bank is integrated, fact-reviewed, and tested in the actual app.
