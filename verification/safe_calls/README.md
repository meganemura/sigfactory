# The value of a condition with a safe call in it

At b42c11e76 with scarp, none of these is wrong.

| File | What it asks | Result |
|---|---|---|
| `product_cases.rb` | 37 ways to make a value that is nil because a receiver is nil, each used in 27 ways | 999 rows, 507 with a type |
| `random_cases.rb` | random programs of locals written in conditions, with safe calls | seed 7, 600 programs, 86 with a type |
