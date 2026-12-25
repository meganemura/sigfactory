# Where two rules meet

Forms in which the answer of one typing rule goes into another one, on main at 72664fcac.

- `plain_cases.rb`: 93 forms in plain Ruby. What a block answers (B), parameters of private class methods (P), constants (C), `retry` (R), a nil test that raises (N), and a write before an exit (E).
- `booted_cases.rb`: the same forms in a booted Shop, where the rules that ask who can call a method have their answer. `PART=B1-B10` picks them. Each form has names of its own, since a rule that holds a name holds it in every form.
- `rails_shop_cases.rb`: 134 forms of jobs (`j_`), mailers (`m_`), CurrentAttributes (`c_`), the state of a record (`s_`), `presence` and `in?` (`p_`), tokens (`t_`), helpers that build HTML (`w_`), lengths of time (`d_`), joined values (`v_`), what a library's body gives (`g_`), and constants (`k_`). `ONLY` picks them by a pattern of names. Ruby's values come from `../views_and_cycles/truth.rb`.

## What was found

One wrong type, by one cause that was known: `none&.size && 1` is `::Integer` where it gives nil. It shows in what a private class method (P6) and a job (`j_safe_and`) are handed. Other forms with the same expression, as `none&.size || :late`, are right.

## How to read a run

- One form can take the types from all others in its Shop, as an alias of `perform` does. Run such a form alone: `j_alias`, `j_deserialize`, `j_serialize`, `j_around`, `j_before_replace`, `j_retry`, `m_job`, `s_internals`, `s_ivar_set`, `g_low`, `g_job_*`, `g_prepare`, `k_right`, `k_job_*`, `k_prepare`.
- `c_retry`, `g_retry`, `k_env`, and `k_presence` stay untyped, and so say nothing of the rule they were written for.
- `p_` and `s_presence`, `s_in` need `QUIET=test/probes/kept-values/control_shop_cases.rb`, since a gem and a module of the Shop hold those types. `in?` stayed untyped even so, the control `p_in_text` too, so its forms say nothing.
- `w_sanitize`, `w_link`, and `w_mail_none` say `HOLE` beside a right type: Ruby gives a SafeBuffer, and the row's value is its text. `strip_tags` has no type.
