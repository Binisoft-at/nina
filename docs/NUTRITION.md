# The nutrition score

One number from 0 to 100 for a day: how well the day fits your plan and how good the food itself
was. It is built from published nutrition research, but how the pieces are put together is Nina's
own choice. It is not a medical instrument.

Only what you log in Nina counts – never Apple Health – so every device shows the same number.

## How the number is made

The score has 15 parts in three groups. Each part gets a quality from 0 to 100 and has a weight;
the day's score is the weighted average of the parts that can be judged, minus a little for alcohol.

| Group | Part | Points | All points at | No points at | Source |
|---|---|---|---|---|---|
| Your plan | Calories | 14 | within your day band (10 % or 150 kcal) | 40 % off the target | your plan |
| | Protein | 16 | the target (90 % counts as reached) | a quarter of the target | ISSN 2017 |
| | Protein per meal | 5 | every meal at the plan's minimum | none | Schoenfeld & Aragon 2018 |
| | Training fuel | 5 | 90 % of the carbs target on training days | half of it | ACSM/AND/DC 2016 (the line is Nina's own) |
| Food quality | Fiber | 12 | 12.5 g per 1,000 kcal | 3 g | WHO 2023, EFSA |
| | Sugar | 4 | up to 18 % of calories | 36 % | WHO 2023, EU label reference |
| | Saturated fat | 7 | up to 8 % of calories | 16 % | HEI-2020, WHO 2023 |
| | Salt | 7 | up to 1.1 g sodium per 1,000 kcal (+460 mg on training days) | 2.0 g | HEI-2020 |
| | Healthy fats | 4 | 2.5 × as much unsaturated as saturated fat | 1.2 × | HEI-2020 |
| This week's foods | Vegetables | 6 | 240 g a day (potatoes don't count) | none | WHO |
| | Fruit | 4 | 160 g a day (dried fruit counts double) | none | WHO |
| | Whole grains | 4 | 90 g dry grain a day (75 g for women) | none | AHEI-2010 |
| | Nuts and beans | 4 | one portion a day (28 g nuts, 100 g beans/lentils/tofu) | none | AHEI-2010 |
| | Red and processed meat | 4 | none | 1.5 portions a day (113 g meat, 43 g sausage) | AHEI-2010 |
| | Variety of plants | 4 | 30 different plants in 7 days | 5 | American Gut Project |

Between the two lines the quality goes up or down evenly. Alcohol takes 0.3 points off per gram,
at most 15 (WHO 2023). The food-quality lines are the same as in Hera, so both apps read a day alike.

## When a part is left out

A part your log can't tell is left out, and the others count for more. Missing data never counts
as 0.

- **No goals set**, or **coaching paused**: the plan parts are left out.
- **Protein per meal** only counts when My Plan sets a minimum per meal. It counts meals the same
  way as the pills on Today.
- **Training fuel** only counts on training days with a carbs target.
- **A nutrient** counts when the foods that list it make up at least 80 % of the day's calories
  (quick "350 kcal" entries list nothing). Protein and training carbs that already reach their
  target count anyway – a quick entry can only add to them.
- **This week's foods** look at the day and the 6 days before (today: the 7 days before). They need
  3 logged days, and at least 60 % of the calories must come from foods with a food group and a
  weight – dishes, recipes and quick entries don't tell what is in them. Days marked "Log Is
  Incomplete" are left out.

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
  was measured and a tip. ⓘ next to a part says how it is worked out and where the line comes from.
  A part left out says why ("Not judged – rest day."); when a whole group waits for the same
  reason, it says so once ("These count once the day is over."). Alcohol shows what it took off.
  ‹ › go to the day before or after (up to 90 days back). A day with too little logged has "Add
  What's Missing" (up to 30 days back, as far as Log Food goes).
- **Progress → Nutrition** (Mac: Nutrition, ⌘5): the "Nutrition score" card – this week's average (last week's until
  this week has 4 scored days), the last 8 weeks as bars and the newest day.
- **Ask Nina**: "Why was yesterday's score only 64?" reads the same numbers.
- **Links**: `nina://score` opens today's score, `nina://score?day=2030-03-14` that day's.
- Not on the Apple Watch.

**Settings → Show nutrition score** (iPhone and iPad: under Goals & Plan and Meals; Mac: Settings →
General) turns it off or on, on all your devices. Off hides it everywhere, `nina://score` opens
Today, Ask Nina leaves it out and Nina stops passing it on to Hera and Thalia.

## Hera

With "Deliver to Hera" on (and the nutrition score shown), Nina puts the scores of the last 62 days
into a small file that only Hera on the same device reads (docs/HERA.md). Hera then shows Nina's
number instead of its own nutrition score.
