# Renaming a call by a name that one family answers

A rule on paper lets a rename edit `x.m` on an untyped receiver where every definition of `m` belongs to the method that is renamed. It says nothing about `x`: it says what the call can reach.

`ways.rb` reads the rule's conditions as worded, renames 13 small programs where they hold, and runs each before and after. The conditions hold in all 13, and 10 change what they give.

## What the rename has to keep

For each object that `x` can be, the call before and the call after must do the same. That is three questions about objects and one about the call.

| | Holds where | Fails today |
|---|---|---|
| 1 | Every object that answers `m` answers with a def of the family | a stand-in class, a `Class.new`, or a def on one object in a test, and a class in a script |
| 2 | No object answers the new name | no row; see below |
| 3 | An object that does not answer `m` treats both names alike | a setting, the encrypted credentials, a column of a view, a JSON key |
| 4 | The call reads and does nothing else | `x.m += 1`, `x.m \|\|= 1` |

A delegator and nil pass: one forwards either name, the other raises for both.

## The condition for each

1. **Every `def m` in every text belongs to the family.** The text allows `m` to stand as a def anywhere in the app, and asks only the booted app whose def it is. Tests and scripts are not booted. An earlier text of the rule had this condition.
2. **The booted app is asked about the new name as well.** The text asks the signatures. A name that a macro makes on a library's class stands in no signature and in no text.
3. **An answer by key is found in three places, and each has its question.**
   - `SETTINGS.m = 5` spells the key as a call of `m=`. So `m` as the name of a write takes the rule away, unless the write is the family's own `m=`.
   - `Rails.application.credentials.m` spells the key in an encrypted file, which no reading of texts sees. The receiver shows it: a chain that starts at a constant of a library, such as `Rails`, is not a receiver the rule may settle.
   - A key can stand in any file of the app: `structure.sql`, a JSON file, a CSV file. So the search takes every file that git lists, and not a list of kinds.

   What is left is a key that comes from outside at run time, which the rule names as its assumption.
4. **A write with an operator is refused.** `x.m += 1` calls `m` and `m=` by one word. No edit of the word is right while `m=` keeps its name.

A name that code puts together at run time can answer the old name or the new one, and code that rescues `NoMethodError` can read the name. Both are known limits of the rule and are not in these programs.

```bash
BUNDLE_GEMFILE=<an app with Rails and sqlite3>/Gemfile bundle exec ruby verification/one_family_names/ways.rb
```
