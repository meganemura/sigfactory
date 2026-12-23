# Forms against the results of Active Job and Active Record methods

`SIGFACTORY=<checkout> ruby jobs.rb`, `ruby records.rb`, and `ruby more.rb` write a folder of cases for `bin/probe` into the current folder (`job/`, `rec/`, `old/`, `n2/`), one form per shop, since one form takes the types from the others.
`SHOP=<a copy of the shop with its database> ruby real.rb job/NAME_shop_cases.rb` boots the shop with the form and prints what the call gives.
A case whose stated value is `nil` only shows the written type: compare it with what `real.rb` prints.
`uses.rb.txt` is a class of ordinary calls, to put in `app/models/uses.rb` of a shop with three jobs (`A1Job`, `MailJob`, `ApplicationJob`) and read what `sigfactory check` prints.

At commit 2507dbb41f1441b0ff3e3d05c4b6bd832f3c5bae, Rails 8.1.4.1, Ruby 3.4.10, both checkers unless noted:

- `freeze` of the model's own, `_run_destroy_callbacks`, `_run_touch_callbacks`, and `with_transaction_returning_status` of its own: `destroy` and `touch` keep their type and give `:odd`. At commit 6a6712a0 `save` and `destroy!` do the same (`old/`, scarp).
- `scope :odds, -> { all } do def records = [...] end`: `Rec.odds.destroy_all` keeps `Array[Rec]`.
- `J1Job.perform_later(Pretend.new)` where `Pretend#is_a?` says yes to every class.
- The other 25 forms on jobs and 18 on records have no type or a right one (scarp).
- `uses.rb.txt`: two lines more than at 6a6712a0, `order.destroy.destroyed?` and `A1Job.perform_later(1).job_id`. Both calls fail where a callback halts, so they are no mistake of the types.

At commit 314df155a7a8391ea620235692a5708172a34fe8, same Rails and Ruby:

- The forms of `jobs.rb` and `records.rb`, and those of `more.rb` (32 further ways to change what a save, a destroy, a touch, and a queued job end in), have no wrong type with scarp. Where a type is written, it holds what `real.rb` prints.
- `x2` and `x3` of `more.rb` (`with_connection` of the model's own) break the boot, so they say nothing.
- A type that stands: `destroy` as `Rec | bool | nil`, `touch` and `save` as `bool | nil`, `destroy_all` as `Array[Rec]`, `perform_later` of a job that halts as `Wrap | false`.
- `uses.rb.txt`: the same two lines more than on main (57a1d3f0) as before.
