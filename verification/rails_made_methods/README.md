# Methods that Rails makes: counterexamples for five rules

Asked of five rules at 9adcadd03: `connection` and `lease_connection`, `merge` with an association that only adds names, `deliver_later`, `authenticate_by` with `find_by_<name>_reset_token`, and `String#inquiry` with its questions.
A form is one small change of the fixture shop (`forms.rb`). Ruby 3.4.10, Rails 8.1.4.1, scarp.

- `ruby write_cases.rb DIR` writes each form as a case file of `bin/probe`, one shop a form.
- `ruby write_merged.rb DIR NAME+NAME ...` puts forms of different rules into one shop. Only a HOLE is conclusive there: `c_configs_push`, `c_string`, `c_env_only`, `c_adapter_ivar`, `d_receiver_name`, and `d_production` were `untyped` in a merged shop and wrong alone.
- `SHOP=<a shop with its schema> ruby ../unshared_objects/real.rb FILE...` gives the value in a booted shop. `d_production` and the `c_env` forms need `RAILS_ENV=production`, and the last two `DATABASE_URL=legacy://localhost/x`.

Every case file states 7, so a control, a name with a `0`, says HOLE where its type is right: it shows that the rule gives a type there.

## Wrong types

| Form | Written | Value | Cause |
|---|---|---|---|
| `c_env_url`, `c_env_only` | the SQLite3 adapter | another adapter | `DATABASE_URL` names the database of the environment that runs, not of the one that booted |
| `c_packs`, `d_packs`, `c_script` | the adapter, the job | another adapter, 7 | the text that changes it is in a folder that `Subclasses.texts` does not read |
| `c_configs_push` | the adapter | another adapter | `configurations.configurations <<` adds a configuration with no `=` |
| `c_string` | the adapter | another adapter | `establish_connection` in a string of code |
| `c_temporary` | the adapter | another adapter | `DatabaseTasks.with_temporary_pool` |
| `c_adapter_ivar` | the adapter | another adapter | `@adapter_class` of a configuration, written by name |
| `d_production` | a job or false | 7 | `config.action_mailer.delivery_job =` in the file of an environment that did not boot |
| `d_receiver_name` | a job or false | 7 | a local with the name `action_mailer` holds `ActionMailer::Base` |
| `m_mutates` | the relation | 7 | a method of the association's module calls `extending!`, and the merge copies what it added |

`m_plain_mutates`, the same `extending!` with no module on the association, is wrong before these rules too (fb41dce72).

No form of a password or of a text's question was wrong, and `t0_env` has no type, so `t_env` shows nothing.

## The connection, second round

`connection_second.rb` holds 30 forms on `connection` at head 4fdf179bc, which closes every row above that names it. `ruby write_second.rb DIR` writes them. The controls `e0`, `e0_reads`, and `e0_adapter_file` have the type. Of the other 27, 17 are written as the SQLite3 adapter and give something else:

| Forms | Value | Cause |
|---|---|---|
| `e_gem`, `e_gem_indirect` | another adapter | a gem of the lock that only production loads registers an adapter, and does not itself depend on activerecord |
| `e_yaml_erb` | another adapter | the ERB of `config/database.yml` registers it in production |
| `e_vendor`, `e_hidden`, `e_other_ending` | another adapter | the file that registers it is under `vendor/`, in a hidden folder, or has another ending |
| `e_two_files`, `e_const_get`, `e_module_parent` | another adapter | `ConnectionAdapters` and `register` do not stand in one text |
| `e_checkin`, `e_checkin_below`, `e_available` | another adapter | a connection that the pool did not make is put into it |
| `e_config_ivar` | another adapter | `instance_variable_set("@#{name}", value)` on the configuration |
| `e_state`, `e_state_struct`, `e_handler_send` | 7 | another handler, through `IsolatedExecutionState[:active_record_connection_handler]` or a send |
| `e_base` | nil | `prevent_permanent_checkout` under a computed name |

`e_yaml_erb` needs `RAILS_ENV=production`. A form that defines `connection_pool` on a model does not boot, so it is not among them.
