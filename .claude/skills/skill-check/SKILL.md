---
name: skill-check
description: Use before changing a viOS skill or agent, and once a month on a schedule. Tests a rule with and without it on real past tasks, keeps what helps and proposes cutting what doesn't.
---

# Skill check

Skills hold judgment. If a test, a type or the Ship workflow could enforce a rule, move it there and delete it from the skill.

## Test one edit
1. Write down what the edit should change, and pick 3 real past tasks where it would matter.
2. Run each task twice with fresh agents, on the model that normally does it: one with the current skill, one with the edited one. They write to scratch files only, and neither knows it's a test.
3. Label the results A and B at random. A third agent, told only the task and what the owner chose or wanted, picks the better one and says why.
4. **Keep** the edit if it wins at least 2 of 3 and loses none. Otherwise drop it. To test an existing rule, compare with it removed; if nothing gets worse, propose deleting it.

Three tasks are a hint, not proof. Say so when reporting.

## Monthly run
1. Stop if an open issue is labelled `loops-paused`.
2. **Score.** Read `design-principles/picks.md`: how often did the recommendation match the owner's pick, by kind? Under 10 rows, say it's too early.
3. **Find friction** in the month: reviewer blocks, reverts, things the owner corrected twice.
4. Pick the one edit most likely to help, or one rule that looks unused, and test it as above. One per month.
5. **Report** the score, the test and the exact wording to add or cut. The owner decides; skills ship only with their yes.
