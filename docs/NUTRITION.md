# The nutrition score

One number from 0 to 100 for a day: how well the day fits your plan and how good, complete and
varied the food itself was. It is built from published nutrition research, but how the pieces are
put together is Nina's own choice. It is not a medical instrument.

Only what you log in Nina counts – never Apple Health – so every device shows the same number.

## How the number is made

The score has 17 parts in three groups: 40 points for your plan, 60 for the food. Each part gets a
quality from 0 to 100 and has a weight; the day's score is the weighted average of the parts that
can be judged, minus a little for alcohol.

| Group | Part | Points | All points at | No points at | Source |
|---|---|---|---|---|---|
| Your plan | Calories | 14 | within your day band (10 % or 150 kcal) | 40 % off the target | your plan |
| | Protein | 16 | the target (90 % counts as reached) | a quarter of the target | ISSN 2017 |
| | Protein per meal | 5 | every meal at the plan's minimum | none | Schoenfeld & Aragon 2018 |
| | Training fuel | 5 | 90 % of the carbs target on training days | half of it | ACSM/AND/DC 2016 (the line is Nina's own) |
| Food quality | Fiber | 9 | 12.5 g per 1,000 kcal | 3 g | WHO 2023, EFSA |
| | Sugar | 3 | up to 18 % of calories | 36 % | WHO 2023, EU label reference |
| | Saturated fat | 5 | up to 8 % of calories | 16 % | HEI-2020, WHO 2023 |
| | Salt | 5 | up to 1.1 g sodium per 1,000 kcal (+460 mg on training days) | 2.0 g | HEI-2020 |
| | Healthy fats | 3 | 2.5 × as much unsaturated as saturated fat | 1.2 × | HEI-2020 |
| | Vitamins & minerals | 10 | each of ten at its reference (70 % already gives 85 of 100) | none of them | EFSA 2017 (the curve is Nina's own) |
| This week's foods | Vegetables | 5 | 240 g a day (potatoes don't count) | none | WHO |
| | Fruit | 3 | 160 g a day (dried fruit counts double) | none | WHO |
| | Whole grains | 3 | 90 g dry grain a day (75 g for women) | none | AHEI-2010 |
| | Nuts and beans | 3 | one portion a day (28 g nuts, 100 g beans/lentils/tofu) | none | AHEI-2010 |
| | Red and processed meat | 3 | none | 1.5 portions a day (113 g meat, 43 g sausage) | AHEI-2010 |
| | Variety of plants | 3 | 30 different plants in 7 days | 5 | American Gut Project |
| | Variety | 5 | 5 food groups on the day and 20 different foods in 7 days | 1 group, 5 foods | FAO 2021 (the 20 foods are Nina's own) |

Between the lines the quality goes up or down evenly. Alcohol takes 0.3 points off per gram, at most
15 (WHO 2023). The food-quality lines are the same as in Hera, so both apps read a day alike.

### Vitamins & minerals

Ten of them: vitamins C, D, E and B12, folate, calcium, iron, magnesium, zinc and potassium – the
same ones and the same reference values as the nutrient markers (EFSA, for the sex and age in your
goals; without them the lower value). Each counts up to its reference: 70 % of it gives 85 of 100
(EFSA's average requirement is about 80 % of the reference, so most people are covered there), the
reference all, more adds nothing. The part is the average of the ones that can be judged.

- **Unknown, not low.** A vitamin or mineral counts on a day when the foods that list it make up at
  least 60 % of the day's calories (the markers' line; many labels list no vitamins). The rest of the
  day is assumed to bring the same. With fewer than 5 of the ten known, the part is left out that
  day ("too few foods list vitamins and minerals") and the others count more.
- **Today** reads them at the day's pace: what you ate so far, as if the rest of your calorie target
  brings the same – so a morning isn't "low".
- The sheet names the low ones (under 70 %) and the unknown ones; the tip names the lowest – vitamin
  D only when nothing else is low: food alone rarely reaches it, most of it is made in the skin in
  sunlight.

### Variety

Two halves, averaged:

- **Food groups of the day** – grains and potatoes, beans and lentils, nuts and seeds, dairy, meat
  and fish, eggs, vegetables, fruit; a group counts from 15 g (FAO's Minimum Dietary Diversity for
  Women, 2021, whose leafy-green and vitamin A groups Nina can't tell apart). 5 groups give all
  points, 1 none. Today counts its groups so far, but never fewer than a usual day of the 7 days
  before – a running day can only gain. A day whose foods mostly don't say their group (dishes,
  recipes, quick entries) leaves this half out.
- **Different foods in 7 days** – foods of those groups, not drinks, sweets, oils, dishes or recipes:
  20 give all points, 5 none. Today adds its foods so far to the 7 days before.

### From 1.9.x on (score version 2)

The first 1.9 builds scored 15 parts, the food's 60 points without vitamins and minerals and
without variety (fiber 12, sugar 4, saturated fat 7, salt 7, healthy fats 4, vegetables 6, the other
five food groups 4 each). Now the plan keeps its 40 and the food its 60, but the food parts of
before share 45 of them (each × 0.75, in whole points) and the new parts get 15: vitamins & minerals
10, variety 5. Scores aren't stored, so past days are worked out again with the new parts: a day
whose foods were varied and listed their vitamins rises a little, a monotone day falls a little;
most days move by a few points. Hera and Thalia get the number as before; Hera's file says score
version 2 and lists the two new parts with the others.

## When a part is left out

A part your log can't tell is left out, and the others count for more. Missing data never counts
as 0.

- **No goals set**, or **coaching paused**: the plan parts are left out.
- **Protein per meal** only counts when My Plan sets a minimum per meal. It counts meals the same
  way as the pills on Today.
- **Training fuel** only counts on training days with a carbs target.
- **A nutrient** counts when the foods that list it make up at least 80 % of the day's calories
  (quick "350 kcal" entries list nothing). Protein and training carbs that already reach their
  target count anyway – a quick entry can only add to them. Vitamins and minerals need 60 %, and
  at least 5 of them (see above).
- **This week's foods** look at the day and the 6 days before (today: the 7 days before). They need
  3 logged days, and at least 60 % of the calories must come from foods with a food group and a
  weight – dishes, recipes and quick entries don't tell what is in them. Days marked "Log Is
  Incomplete" are left out. Variety is one of this week's foods and follows the same rule.

## Today, past days and weeks

- **Today** shows "68 so far" once you have logged a third of your calorie target. Until then: "Log
  a bit more to see today's score". The plan parts count once the day is over; today shows what is
  left instead ("820 kcal and 45 g protein left", from your plan, without the activity bonus).
  Today marked "Log Is Incomplete" has no score so far either.
- **A past day** gets its score when at least half of its target is logged and it isn't marked
  incomplete – the same rule as "Not enough logged" on Your day – and enough parts can be judged
  (40 of the 100 points). Otherwise it says why it has no score: it offers to add what's missing,
  or says what would let more parts count (your goals, 3 logged days for this week's foods, foods
  with full nutrition facts).
- **Bands**: 80 and up Excellent, 65 Good, 50 Fair, below that "Room to grow".
- **A week** (Monday to Sunday) is the average of its scored days, once 4 days have a score.

## Where you see it

- **Your day** (Today, at the end of the day's list; on iPad and Mac in the day column): "Nutrition
  score 74 · Good" with its ring and the part with the most room. The card shows on past days with
  food and on today from the evening (19:00, or 30 minutes after your last meal); today's reads
  "Nutrition score 68 so far" with a dashed ring, or "Log a bit more to see today's score". Your
  day's "More" shows it too. Today's summary at the top stays as it is.
- **Tap it** for the whole score: the number, the band, whether it's final or so far, the week, and
  the three groups – Your plan, Food quality, This week's foods – each part with its points, what
  was measured and a tip. Vitamins & minerals adds which are low and which unknown ("Low: vitamin D
  25 %, folate 55 % · Unknown: zinc"), Variety which groups would add one to the day ("Fruit, beans &
  lentils or nuts & seeds would add a group."). ⓘ next to a part says how it is worked out and where
  the line comes from.
  A part left out says why ("Not judged – rest day."); when a whole group waits for the same
  reason, it says so once ("These count once the day is over."). Alcohol shows what it took off.
  ‹ › go to the day before or after (up to 90 days back). A day with too little logged has "Add
  What's Missing" (up to 30 days back, as far as Log Food goes).
- **Progress → Nutrition** (Mac: Nutrition, ⌘5): the "Nutrition score" card – this week's average (last week's until
  this week has 4 scored days), the last 8 weeks as bars and the newest day.
- **Ask Nina**: "Why was yesterday's score only 64?" reads the same numbers – with each vitamin and
  mineral (low, fine or unknown), the day's food groups and the week's different foods, so Nina can
  suggest foods that fill a gap and still fit the calories and protein left.
- **Links**: `nina://score` opens today's score, `nina://score?day=2030-03-14` that day's.
- Not on the Apple Watch.

**Settings → Show nutrition score** (iPhone and iPad: under Goals & Plan and Meals; Mac: Settings →
General) turns it off or on, on all your devices. Off hides it everywhere, `nina://score` opens
Today, Ask Nina leaves it out and Nina stops passing it on to Hera and Thalia.

## Hera

With "Deliver to Hera" on (and the nutrition score shown), Nina puts the scores of the last 62 days
into a small file that only Hera on the same device reads (docs/HERA.md). Hera then shows Nina's
number instead of its own nutrition score.
