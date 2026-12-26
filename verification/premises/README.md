# Open premises

Totals after the trial edits on local copies, before the additional library review.

| Application | Application checks | Unverified library or Ruby facts | Open | Above 20 |
| --- | ---: | ---: | ---: | ---: |
| Writebook | 11 | 34 | 45 | 25 |
| Campfire | 127 | 35 | 162 | 142 |

Run the calculation with two counts per input line.

```sh
printf '11 34\n127 35\n' | ruby totals.rb
```

## Writebook after further review

Of 34 outstanding library or Ruby facts, 20 were checked for the
pinned application paths. That leaves 14 outstanding facts and 11
application checks, or 25 open premises. Reaching 20 requires five
more. The Campfire total is unchanged.

```sh
printf '11 14\n' | ruby totals.rb
```
