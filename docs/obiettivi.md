# Goals System — design specification

> Status: **design draft, revision 2**, no implementation yet.
> Revision 1: brainstorming of 13/12/2026 (PR #28). Revision 2: feedback on PR #28.
> Revision 2.1: clear definition of task (input) and goal (result).
> Constants marked as *tunable* are starting points, to be adjusted with real
> data as was already done for rust and bonus.

## Contents

1. [Principles](#1-principles)
2. [Terminology and link to the code](#2-terminology-and-link-to-the-code)
3. [Anatomy of a goal](#3-anatomy-of-a-goal)
4. [Consistency and milestone](#4-consistency-and-milestone)
5. [The value task and the reading](#5-the-value-task-and-the-reading)
6. [Curves and steps](#6-curves-and-steps)
7. [The task tree (seed task)](#7-the-task-tree-seed-task)
8. [Pack or seed: evaluation](#8-pack-or-seed-evaluation)
9. [Boosted tasks](#9-boosted-tasks)
10. [Low-correlation goals: social life](#10-low-correlation-goals-social-life)
11. [Wizard and editor](#11-wizard-and-editor)
12. [Premium](#12-premium)
13. [Scoring: rust and alignment](#13-scoring-rust-and-alignment)
14. [Task efficiency benchmark](#14-task-efficiency-benchmark)
15. [Weekly recap](#15-weekly-recap)
16. [Inactivity freeze](#16-inactivity-freeze)
17. [Rewards: badges only](#17-rewards-badges-only)
18. [Goal end and maintenance](#18-goal-end-and-maintenance)
19. [Initial catalog](#19-initial-catalog)
20. [Impact on the existing code](#20-impact-on-the-existing-code)
21. [Implementation phases](#21-implementation-phases)
22. [Future (out of scope)](#22-future-out-of-scope)
23. [Open questions](#23-open-questions)

---

## 1. Principles

1. **The app evaluates, the user acts.** No self-assessments. Only observable
   data is used: completed tasks, recorded quantities, objective measurements (weight, balance).
2. **Points stay on tasks.** Goals give direction, steps and badges,
   not points of their own.
3. **Never punish slowing down.** If the pace drops, the roadmap gets longer and
   steps are added.
4. **Every step is reachable within a month.**
5. **No exceptions by topic.** No special rules for health or for
   other areas: all curves are conservative by construction (section 6.4) and
   no goal prescribes diets or workouts.
6. **No custom questions per goal type.** Every exception
   complicates the app and asks for personal data. A goal is created with the same
   three pieces of information: template, start, target.
7. **Everything pre-generated.** A goal's tasks arrive already written, with
   their upgrades already scheduled. At most, the time can be customized.
8. **Reuse the mechanics that exist.** Level up, companion tasks, anchors,
   rust, streaks: the goal combines them, it does not invent parallel ones.

---

## 2. Terminology and link to the code

| Term | Meaning | Where it lives today |
|---|---|---|
| Task | Habit with level, criteria, days, time window | `Task` in `lib/models/models.dart` |
| Task type | `complete` (check), `measure` (number), `maintenance`, `abstinence` | `TaskKind` |
| Rust | Neglect in [0,1]; weighs the task's points up to ×2 and pauses the bonus | `Task.rust`, `rustWeightOn`, `bonusHealthOn` |
| Companion task | Task born at another task's level up, tied to its level | `Task.companionOf`, `companionLevel` |
| Anchor | Shared identity of a task across blueprints (`wake`, `breakfast`…) | `anchorKey`, `triggerAnchorKey` |
| Pack | Blueprint of tasks with pre-scripted upgrades | `HabitPack`, `TaskSeed`, `PackUpgrade` |
| Presence | Day on which the user interacted; absent days are neutral | `presentDays`, `wasPresent` |

New terms:

| Term | Meaning |
|---|---|
| **Goal** (`Goal`) | Target with start, target value, value task and a roadmap of steps |
| **Goal template** | Pre-packaged goal in the catalog |
| **Value task** | The task that defines the goal's value |
| **Seed task** | The root of the goal's task tree (often the same as the value task) |
| **Task tree** | The seed task plus the tasks it unlocks through level ups |
| **Boosted task** | Task with a special mechanic, not available in the classic wizard |
| **Step** | Intermediate stage of the roadmap, reachable within ~1 month |
| **Pause** | State of the app when frozen for inactivity |

---

## 3. Anatomy of a goal

### 3.1 Tasks and goals: the rule

- **Task = input.** A behavior you control: what you do. It is measured in
  volume, consistency and quality.
- **Goal = result.** Something you end up holding, regardless of
  how you got there.

**Validity test:** *"If I reach this value, do I have something I didn't have before?"*

| Candidate | Passes the test? | So |
|---|---|---|
| Lose 5 kg | yes | goal |
| Run 10 km in one go | yes | goal |
| Pass 30 ECTS credits / 5 exams | yes | goal |
| Have €3,000 saved | yes | goal |
| Study 15 hours a week | no | task (or identity goal) |
| Eat 1,800 kcal a day | no | task |
| Run 3 times a week | no | task |

**Identity goals are the exception:** there the result *is* the behavior
kept up over time ("being tidy" means doing the things a tidy person does every
day). That is why they are the only goals evaluated on the tasks themselves.
"Study 15 hours a week" is therefore not a numeric goal: it is a task,
or an identity goal ("being a consistent student").

### 3.2 How tasks touch the roadmap

- **The curve and the pace are computed only from the result** (a reading or the
  maximum of a performance). Tasks never move the curve on their own: doing
  more hours does not advance the goal, passing an exam does.
- Tasks come in three ways:
  1. **they grow the tree**: their level ups unlock branches (more input);
  2. **they feed the benchmark**: high adherence with a stalled result means
     they are the wrong tasks (section 14);
  3. **they show the effort** in the recap (volume and records), without
     confusing it with progress.
- **Rare results** (exams): steps are tied to events instead of being
  monthly (6.3). Between one event and the next, the visible progress is the
  growth of the tree.

### 3.3 Components

Every goal has:

1. **a template** from the catalog (or a custom template, premium);
2. **a value task**, often boosted, from which the current result is read;
3. **an evaluation**: consistency or milestone (section 4);
4. **start and target**;
5. **a curve** and the roadmap of steps derived from it;
6. **a task tree**: the seed task and any additional tasks that
   unlock through level ups. For many goals the seed task alone is enough.

There are no longer two separate families (numeric and identity) with
different mechanics. There is a single object, and the evaluation and the shape of the tree change:

| | Evaluation | Value | Tree |
|---|---|---|---|
| **Identity** (tidiness, routine, consistent student) | consistency | health and level of the tree's tasks | several branches |
| **Result** (weight, savings, 10 km, exams) | milestone | maximum of a performance or latest reading | seed (the main input) plus any supporting tasks |
| **Abstinence** | consistency | streak of the boosted task | seed only |

---

## 4. Consistency and milestone

They are two different evaluation systems and they cannot be hidden: they change
how the value is read. However, **the user does not choose them**: it is written in the
goal template. With the rule of section 3.1 the choice is automatic:
**result goals are milestone goals; identity goals and abstinences
are consistency goals.**

**Consistency goal** (identity goals and abstinences only). The result is the
behavior kept up.

- Value: health and levels of the tree's tasks (identity) or streak (abstinences).
- The value **can go down**: if you stop, rust rises and the goal moves back.

**Milestone goal.** Measures a result that, once obtained, stays.

- Value: **maximum reached** in a performance (e.g. running 10 km in one go), or the
  **latest reading** when the quantity is a state (weight, balance).
- A step that has been reached stays reached.

| Template | Evaluation | How the value is read |
|---|---|---|
| Exams / credits | milestone | total passed (event reading) |
| Run 10 km | milestone | maximum |
| Weight | milestone | latest reading (7-day average if denser) |
| Savings | milestone | latest reading |
| Tidiness, routine, focus | consistency | health and levels of the tree |
| Abstinence | consistency | streak |

---

## 5. The value task and the reading

Every goal has **a single value task**. The other tasks in the tree help
reach it but do not define the value.

The value task measures the **result**, never the effort. Allowed:

- **maximum of a performance number task** (distance of a single run,
  maximum load): this is the simplest case and the first to implement;
- **reading** of a state (weight, balance);
- **event reading** of a discrete result (exam passed, with its credits).

Not allowed as a value: sums and averages of volume (hours, sessions, total km),
which remain inputs.

**Reading** (weight, balance, exams): the value task is a **boosted reading
task**, weekly on the weekend for states, on event for discrete results. It is not a
self-assessment but the entry of a measured figure. It is recorded like a number (the
value entered is the measurement), and it gives points not for the value itself but for
having done it (like a check), so it does not reward a "good" number or punish a "bad" one.

---

## 6. Curves and steps

### 6.1 Starting data

- **start** `V0`: the value task's current value when the goal is created;
- **target** `V1`;
- **curve**: written in the template;
- **initial estimated duration** `T0`: proposed by the template based on the distance.

**The initial duration is openly an imprecise estimate.** The preview says so
("starting estimate, it will be corrected based on your data") and the roadmap
corrects itself with the real pace (6.3).

### 6.2 The curves

Progress fraction `f(u)` in `[0,1]`, with `u = t / T`.
Expected value: `V(t) = V0 + (V1 − V0) · f(t/T)`.

| Curve | `f(u)` | Examples |
|---|---|---|
| **Linear** | `u` | Savings, exams/credits over the year |
| **Saturating** | `(1 − e^(−k·u)) / (1 − e^(−k))` | Weight, running times and distances, strength |
| **Accelerating** | `(e^(k·u) − 1) / (e^k − 1)` | Followers, audience, growth with a network effect |
| **S-shaped** | normalized logistic | Learning a skill |
| **Stepped** | fixed steps with consolidation plateaus | Waking up earlier, gradual reductions |

`k` is the curvature (*tunable*, default 3).

**Money: savings only.** There is a single template, "Savings", linear.
Investors have no template: the result depends on the market more than on them,
and in practice their behavior is making periodic deposits, that is, saving.
Entrepreneurs use the premium custom goal.

### 6.3 Steps and adaptation

The distance between steps is fixed **in time**:

1. maximum duration of a step `H = 30 days` (*tunable*, minimum 14);
2. number of steps `N = ceil(T / H)`;
3. step `i` is due at `t_i = i · T / N` and is worth `V(t_i)`, rounded to a
   readable granularity (0.5 kg, €50, 1 exam…).

**Event-anchored steps.** When the result only comes at specific
moments (exam sessions), steps are not monthly but match the
events declared at creation (e.g. exam session dates). Between one event and
the next, the one-month rule applies to the tree: every ~30 days at least one
level up or new branch must be reachable.

Adaptation:

- after at least 3 readings over 3 weeks, `T̂` is estimated by fitting only the
  curve's time scale;
- smoothing `T_new = T + 0.5·(T̂ − T)`, maximum change ±30% per recalculation;
- recalculation at every step reached and at every weekly close;
- steps already reached are not touched; if the pace slows down **steps are added**,
  if it speeds up they get closer.

### 6.4 Conservative curves for everyone

No guardrails by topic. A single rule, the same for every template: **the initial
estimate `T0` is conservative** (calibrated on a pace anyone can sustain) and
only real data can shorten it, by at most 30% per recalculation. A
fast user gets there sooner because they prove it, not because they ask for it.
No template prescribes diets, calories or workout plans.

### 6.5 Creation

1. Pick the template from the catalog.
2. Start: read from the value task if it already has data, otherwise asked once.
3. Target.
4. Preview: curve, first steps, estimated date (with the note that it is a
   starting estimate), task tree.

No profile questions or per-type questionnaire.

---

## 7. The task tree (seed task)

### 7.1 The mechanism

A goal does not apply a whole pack. It starts from **a seed task** (often
boosted) and the other tasks unlock **through level ups**, using the
companion task mechanic that already exists (`companionOf`, `companionLevel`):

- every task in the tree has **pre-scripted upgrades** like pack tasks;
- some upgrades bring along an **additional task** that is born as a
  companion of the task that levels up;
- the companion stays tied to the main task's level: if the main task drops
  below that level, the branch withdraws (current behavior);
- the main task can only level up further if the companion is in good health
  (current behavior).

The result is a **tree that grows with the goal**, easy to represent in
a picture: the root at the bottom, a new branch at every level up that provides one.

### 7.2 Rules

- **All tasks in the tree are pre-generated**: name, criteria, type and upgrades
  cannot be edited. Only the time window can be changed.
- **An identity goal is completed** when all the tasks in the tree are
  unlocked, at the **maximum level** of their path and in **full health**
  (rust below a minimum threshold, *tunable* 0.05).
- **The user's tasks cannot become tree tasks**: they have no
  predefined upgrades. The only exception: if a user task already meets the
  final state of a branch, the goal can recognize it as a completed branch.
- If the branch requires an anchor that already exists (e.g. `wake`), the
  existing task is reused as in packs.

### 7.3 Example: "Being tidy"

```
Bed made within 30 min of waking up        (seed, check co-dependent on wake)
 ├─ LV2 → No clothes on the floor at night (maintenance)
 │         └─ LV2 → 10-minute tidy-up (weekly check)
 └─ LV3 → Clear desk at the end of the day (check)
```

---

## 8. Pack or seed: evaluation

We classified all the task groups designed so far (the 5 packs in
`lib/data/packs.dart` and the goals that came out of the brainstorming), asking whether
the tasks are gradual variants of, or a causal chain from, a root task (seed), or
independent habits placed side by side (pack).

| Group | Tasks | Relationship | Natural form |
|---|---|---|---|
| Start light (`starter`) | water, curtains, breathing, bed | independent, micro-habits | **pack** |
| Circadian rhythm (`circadian`) | wake-up → light, melatonin, bedtime | causal chain from waking up (`light` already depends on `wake`) | **seed** (root: wake-up) |
| Morning routine (`morning`) | shower, breakfast, lunch | shower and breakfast already depend on `wake`; meals are gradual variants | **seed** (root: breakfast, or a branch of the circadian tree) |
| Training (`training`) | workout → recovery | recovery depends on the workout | **seed** |
| Productivity (`focus`) | environment, morning session, afternoon session | gradual sessions (anchored to breakfast and lunch), supporting environment | **seed** (root: morning session) |
| Tidiness | bed, clothes, desk, tidy-up | same domain, gradual growth | **seed** |
| Digital detox | phone out of the bedroom → social media at set times | chain | **seed** |
| Study | session → second session | gradual variants | **seed** |
| Abstinences | one boosted task | single-node tree | **seed** |
| Social life | maintenances + asynchronous checks | same domain | **seed** |
| Savings, weight, running | value task + supporting tasks | clear root | **seed** |

**Result:** 10 groups out of 11 have a natural seed form. The only "true"
pack is `starter`, which however is not a goal: it is onboarding content.

**Recommendation: keep a single mechanic, the seed**, and implement it
**by extending the pack blueprint**, not by adding a second one next to it:

- `TaskSeed` and `PackUpgrade` stay;
- `PackUpgrade` gets an `unlocks` field (key of another seed in the
  blueprint, which is born as a companion);
- a blueprint applies only the root right away; the rest arrives with level ups.

Existing packs become trees (roots shown in the table); `starter` stays
as the onboarding starter set. A pack with all its tasks right away is just a
tree whose unlocks are at level 0, so a second mechanic is not needed.

---

## 9. Boosted tasks

Tasks with a special mechanic, missing from the classic wizard.

| Boost | Base | Mechanic |
|---|---|---|
| **Abstinence** | maintenance | Bell-shaped reward (`_bell`), rust on relapses, no level up, closing = closing the goal (`abstinenceConcluded`, ~3τ) |
| **Exponential number** | number | `RewardCurve.exponential` |
| **Reading** | weekly number | Records a measurement; points for having done it, not for the value (5) |
| **Occasion maintenance** | maintenance | Counts only on days when the trigger happened (10) |

**Abstinence as a goal.** It is created only from a "Quit…" goal. The
task is a **maintenance** (intact = clean, reporting = relapse), it keeps the
bell and the rust, and its closing closes the goal. A single container
object (the goal) and a single daily engine (the task).

**Colore dell'astinenza.** Senza level up il colore non può venire dal
livello, e la campana (max 3,3 punti) non raggiunge mai la soglia di
"difficile" della scala punti→livello (LV5 = 4,5). Il colore segue quindi la
posizione sulla campana, `x·e^(1−x)` con x = streak/τ, divisa in terzi: sotto
1/3 facile (primi giorni e coda), sotto 2/3 media, sopra difficile (intorno al
picco della fase critica). Solo visivo: i punti non cambiano
(`SabusScoring.difficultyOf`). Alternative in 22.

**Dove si ottengono:** dagli obiettivi del catalogo e, per chi ha il premium,
dall'editor premium (11).

---

## 10. Low-correlation goals: social life

From field testing: during an interaction it is hard to force yourself to *do*
something (e.g. "make eye contact 5 times"), while it is sustainable to *be careful
not to do* something ("don't drink too much", "don't laugh at your own jokes"). Suggesting
outings is sustainable as a check, but depends on external factors
(current social life, friends' availability).

So social goals use only:

- **maintenances** on behaviors to avoid during interactions;
- **asynchronous checks**, outside the interaction (e.g. "message someone you
  haven't heard from in a month").

**The maintenance gap.** Without a trigger, a maintenance counts as
kept: someone who doesn't go out for a month keeps them all and the streak grows.

**Occasion maintenance (boosted).** A hybrid between check and maintenance:

- the user marks **"the occasion happened"** (one tap, e.g. "I went out");
- only on those days is the task evaluated: intact = success, reported = missed;
- **days without an occasion are neutral**: they don't count, don't break the streak,
  don't repair rust;
- the streak counts occasions, not days.

Several occasion tasks in the same goal share the same signal (the outing is
marked only once). Technically it is an anchor: the seed is the check
"I went out", the others are co-dependent on that anchor with maintenance-style
evaluation.

---

## 11. Wizard and editor

- **Classic wizard** (`task_wizard.dart`): only check, linear number and
  maintenance. Abstinence (with the τ stage) and the exponential curve are removed.
- **Classic editor** (`task_editor_screen.dart`): does not convert a task into a boosted one.
- **Premium editor**: for premium users, lets them create boosted tasks
  and a custom goal (template, value task, evaluation, curve,
  tree). Boosted tasks created here follow the same rules as catalog ones.

---

## 12. Premium

**Free tier limits:** defined last, before the real launch
(organic campaign). Until then everything is unlocked for testers.

Features intended as premium: full catalog, custom goals,
boosted task editor, detailed benchmark, recap history.

**Expired subscription (proposal):**

- **nothing is deleted** and no data is lost;
- ongoing goals beyond the free limit **are paused** (frozen like
  the inactivity pause: streaks, rust and deadlines stopped). The user chooses
  which ones to keep active within the limit;
- the boosted tasks of a paused goal sleep with it (`dormantSince`);
- **exception: ongoing abstinences continue until they close.** Interrupting
  an abstinence journey halfway because a subscription expires is harmful;
- the premium editor is locked; what has already been created stays visible and
  can be reactivated on renewal.

---

## 13. Scoring: rust and alignment

**How it works today** (`sabus_scoring.dart`): the rust weight (`rustWeightOn`, from
×1 to ×2) multiplies **the task's points**, both earned and expected:
it goes into the day's base, not into the bonus. Separately, the
environment's rust pauses part of the **consistency bonus** (`bonusHealthOn`).
The bonus can reach 80% before rust (`bonusReserve`) and 60% after it (`bonusCap`),
so the margin above 60% absorbs light rust. One task brings at most 0.4 to the raw
sum (`taskBonusCap`), its number excess included.
So rust does not eat its own weight.

The only exception: the **excess of number tasks** above the target is weighted by
rust but goes into the bonus, where rust can pause it. Proposal:
leave it as is (exceeding the target on one task must not make up for the others
left behind), and it is already the documented behavior.

**Alignment bonus.** The tasks of an active goal get a
multiplier on **their own points**, like rust: `×1.1` (*tunable*), not
stackable across goals. It goes into the base, not into the bonus, so the bonus
system does not get more opaque. It does not depend on progress along the curve.

---

### 13.1 Punti dedicati a un obiettivo e varianti

- Un'abitudine collegata compare **una volta sola**, con nome e icona della
  variante principale. Collegarne una variante collega tutto il gruppo: punti,
  salute, commento, allineamento e valore automatico contano tutte le varianti.
- **Totale**: punti delle abitudini collegate dalla creazione dell'obiettivo
  (dal primo tratto, se esteso) a oggi, o al traguardo se è concluso. È la somma
  delle righe "Task che contribuiscono" e dei giorni del grafico "Punti nel
  tempo". Bonus del giorno e Tracking non sono attribuiti a un obiettivo.
- Ogni giorno vale con livello e requisiti di allora. Per mantenimento e
  astinenza vale una sola variante al giorno, non la somma.
- **Priorità** (terzo grafico di Trend): una curva per obiettivo, la sua quota
  dei punti dati a tutti gli obiettivi negli ultimi 7 giorni. Si vedono solo gli
  obiettivi con punti nei giorni a schermo. Una task collegata a più obiettivi
  conta per ciascuno; gli archiviati non contano.

## 14. Task efficiency benchmark

*"Are the tree's tasks moving the goal?"*

- **Number:** for every task in the tree, weekly adherence compared with the
  value task's deviation from the curve. After at least 4 weeks and 3
  readings: driving, neutral, to review, insufficient data. Cautious
  wording: it is correlation, not causation.
- **Identity goals:** the rustiest task in the tree and the time to unlock
  the next branch.

---

## 15. Weekly recap

> **No longer shown.** The recap card was removed from the Goals tab, its only
> entry point. The screen and the saved data are still in the code.

On the first opening after the week closes (Sunday). Observed data only.

1. **Goals**: progress against the curve, next step and estimated days.
2. **The week's volume** for every number task (km, hours, pages…), with the
   comparison against the previous week and **personal records** highlighted
   (best week, best day, best single occurrence).
3. **Tasks**: driving and to review, rust grown or cleared, level ups and branches unlocked.
4. Ongoing **streaks** and the next threshold.
5. The week's **points** compared with the previous one.
6. **Badges** earned.
7. **One suggestion** only, the most useful action of the week.

Paused weeks do not generate a recap.

---

## 16. Inactivity freeze

A per-day freeze **already exists**: a day without presence is neutral.

**The problem:** someone who opens the app now and then without using it makes
days "present" on which maintenances and abstinences count as successful. That data does not exist.

**Pause.** App state that freezes Core and environments together.

- **Detection** (*tunable*): no present day for **3 days**, or
  empty presence (in the last 7 days, less than 20% of the check and number
  occurrences recorded). Thresholds to be reassessed with real data.
- **Effects**, retroactive from the start of the period: days neutral even if
  "present", streaks and rust frozen, step deadlines moved forward,
  recap and notifications stopped (a soft reminder remains after 7 days).
- **Resume**: a "Welcome back" screen, starting again from that same day with the
  values from the freeze.
- **Manual pause** for holidays or illness.

---

## 17. Rewards: badges only

No inventory, unlockable themes or boosters for now: the variety is small and
too much gamification takes away professionalism.

| Badge | When |
|---|---|
| First step | first step of a goal |
| Step N | every step (a medal per goal that moves up a grade) |
| Branch | every branch of the tree unlocked |
| Goal reached | target reached |
| Clean | abstinence concluded |
| Record | personal record for weekly volume |
| Maintained | 90 days of maintenance within the band |
| Comeback | step reached after a pause |

Badges give no points and are never lost.

---

## 18. Goal end and maintenance

- **Milestone**: a tolerance band around the target (e.g. ±2%, *tunable*),
  less frequent readings; out of band for 2 readings in a row → a mini
  goal to get back on track.
- **Consistency** (identity): the goal stays reached as long as the tree's tasks
  stay in good health; the tasks can move to `locked`.
- **Abstinence**: the task closes as it does today and a classic monitoring
  maintenance is proposed.

### 18.1 Archiviare o estendere (issue #48)

Al traguardo l'obiettivo passa a `completed` e l'utente sceglie:

- **Archivia**: va nella collezione degli obiettivi raggiunti (`reached`). Dalla
  collezione si può comunque estendere più tardi.
- **Estendi**: il tratto concluso finisce nello storico (`legs`) e ne parte uno
  nuovo dal valore attuale, con nuove tappe calcolate subito (la durata parte
  da quella del tratto concluso, poi la ricalibrazione settimanale la aggiusta).
  Le task collegate restano, le tappe continuano la numerazione.

**Chi sceglie il nuovo traguardo: entrambi.** L'app suggerisce un traguardo che
chiede lo stesso sforzo del tratto concluso: stessa differenza per le unità
lineari (kg, CFU, €, giorni), stesso rapporto per quelle a raddoppi (durata,
distanza, ripetizioni, sprint), mai oltre il doppio. Se il tratto è durato meno
della metà di quanto prevede l'unità era troppo facile e il suggerimento chiede
1,25 volte lo sforzo (*tarabile*). L'utente può tenerlo o scriverne un altro:

- traguardo uguale o più ambizioso del suggerito → **livello di maestria**: al
  traguardo vale una stella (badge `mastery:<id>:<n>`);
- traguardo più facile → va bene, ma niente stella (badge `goal:<id>:<livello>`).

---

## 19. Initial catalog

| Category | Template | Evaluation | Seed |
|---|---|---|---|
| Study | Exams passed / credits | milestone | Study session (number, hours) |
| Study | Consistent student | consistency (identity) | Study session (number, hours) |
| Running | Run X km | milestone | Run (number, km) |
| Body | Weight | milestone | Weight reading (boosted) |
| Money | Savings | milestone | Balance reading (boosted) |
| Sleep | Circadian rhythm | consistency | Wake-up (stepped) |
| Tidiness | Being tidy | consistency | Bed made |
| Focus | Deep work | consistency | Morning session |
| Digital detox | Phone out of the bedroom | consistency | Phone out of the bedroom (maintenance) |
| Social life | Presence at outings | consistency | "I went out" + occasion maintenances |
| Quit | Smoking, alcohol, social media in bed, generic | consistency | Abstinence (boosted) |

**Study: volume, exams or grade?** Applying rule 3.1: volume is input
(like calories for weight), so it is the seed task, not the goal. The value
is the number of **exams passed** (or credits), recorded on event. The **grade**
is not a template: it depends too much on external factors for a curve. Those who want
to work on study consistency in itself use the "Consistent student" identity goal.

---

## 20. Impact on the existing code

### 20.1 New models

```dart
enum GoalEval { consistency, milestone }      // consistency (identity, abstinences) / milestone (results)
enum GoalCurve { linear, saturating, accelerating, sCurve, steps }
enum GoalStatus { active, paused, reached, maintenance, archived }
enum TaskBoost { none, abstinence, exponential, reading, occasion }

class Goal {
  final String id;
  final String templateId;          // template from the catalog, or 'custom'
  final String name;
  final GoalEval eval;
  final GoalCurve curve;
  final double start, target;       // V0, V1
  final String? unit;
  final DateTime createdOn;
  final double horizonDays;         // T, recalculated
  final String valueTaskId;         // value task
  final String seedTaskId;          // root of the tree
  final List<Milestone> milestones;
  final GoalStatus status;
}
```

### 20.2 Changes

- `Task`: `goalId` and `boost` (`TaskBoost`) fields. The tree is derived from
  `goalId` + `companionOf`.
- `PackUpgrade`: `unlocks` field (key of the seed that is born as a companion).
- `HabitPack.applyPack`: applies only the root when the blueprint is a tree.
- `TaskKind.abstinence`: eventually `maintenance` + `boost: abstinence`;
  an alias in the first phase, so as not to touch scoring.
- New evaluation for `boost: occasion` in `taskCounts`, `derivedStreak` and
  `foldRust`: a day without an occasion = neutral.
- `AppData`: `goals`, `badges`, `pauses`, all with empty defaults in `fromJson`.
- `wasPresent`: a day inside a pause is absent.
- Alignment bonus: a factor next to `rustWeightOn` in `taskDayEarned`
  and `taskDayExpected`.

### 20.3 Migration

- Existing abstinences → wrapped in an "Abstinence" goal with the same date and τ.
- Existing exponential numbers → stay as they are, with `boost: exponential` and no goal.
- Applied packs → stay as they are; only new applications follow the tree.

### 20.4 Screens

- **Goals** tab in `shell.dart` between Habits and Trend.
- Goal detail: curve with projection, steps, tree, benchmark, badges.
- Catalog, premium editor, weekly recap, Welcome back screen.
- `task_wizard.dart` and editor: removal of abstinence and exponential.
- `notifications.dart`: reading reminder, step deadline, stop during pause.
- `l10n/strings.dart`: strings in it/en/es/fr.

---

## 21. Implementation phases

1. **Inactivity pause** (independent, already useful at launch).
2. **Foundations**: `Goal`, persistence, Goals tab, number goals with a
   value task, consistency and milestone, monthly steps, linear curve.
3. **Curves and adaptation.**
4. **Trees**: `unlocks` on blueprints, conversion of packs into trees,
   identity goals.
5. **Boosted tasks**: abstinence, reading, occasion, exponential; simplified
   wizard; migration.
6. **Benchmark and weekly recap.**
7. **Badges.**
8. **Premium**: editor, limits, expired subscription.

---

## 22. Future (out of scope)

Not specified here: unlockable themes, restoration boosters, chests (only
earnable, never purchasable), credits and swapping packs/tasks between users.

Possibili aggiornamenti del colore delle astinenze (9, issue #49):

- **Punteggio adattato a costanza e durata.** Il picco della campana (e quindi
  i punti) cresce con la costanza e la durata dell'astinenza, ad esempio con i
  fallimenti passati o la lunghezza della curva (τ) come proxy della
  difficoltà, così che le astinenze più dure arrivino a 4,5 punti (LV5).
- **Ritorno al mapping precedente.** Il colore torna a derivare dai punti
  letti sulla scala dei livelli (`1 + 0,7·LV`) come per le altre task, invece
  che dai terzi della campana; ha senso solo insieme a un picco che raggiunge
  la soglia di "difficile".

---

## 23. Open questions

1. The "I went out" check for occasion tasks: should it be marked by hand or can it
   coincide with entering a dedicated environment (e.g. "Out")?
2. Event dates (exam sessions): are they asked at creation or
   added once they are known?
3. "Full health" threshold for completing an identity goal: is 0.05 rust
   strict enough?
4. Does the `starter` set stay an onboarding pack or become a tree with unlocks at level 0?
