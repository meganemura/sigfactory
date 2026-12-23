# Forms against the types of job and mailer arguments

`ruby forms.rb` writes `s/`, one shop a form, for `bin/probe --env SIGFACTORY_CLOSED_WORLD=1`. Every case states `:odd`, so compare the type with what `SHOP=<a copy of the shop with its database> ruby ../passed_arguments/real.rb s/NAME_shop_cases.rb` prints. The jobs run on the inline adapter.

At commit f6d97b2244fb566557a55a1d5bd812b490a5bfc2 with scarp, 77 forms: 64 right or untyped, 1 under the stated premise, 12 wrong. In these the parameter keeps a type that leaves out the value:

- `j_eval_text`, `j_schedule_text`, `j_shell_text`: the call stands inside a longer string or a shell script. The first was run; the others are texts that `whenever` and `rails runner` run. The same ways take a mailer's type (`m_eval_text`, `m_spec_text`).
- `j_method_unbound`: `PackJob.new.method(:perform).call("wide")`.
- `j_hook_symbol`: a callback for every job takes the list by `map(&:arguments)`.
- `j_patched_reader`: a module put before `ActiveJob::Arguments.deserialize`.
- `j_singleton_later`, `m_concern_class`: a bare `perform_later` or `packed` in a method that the class gets after the boot, by `define_singleton_method` or `extend`.
- `j_record_gid`: a model with its own `to_global_id`.
- `m_process_action`, `m_send_action`, `m_own_missing`: the mailer changes the arguments in its own `process_action`, `send_action`, or `self.method_missing`.

`m_message_args` changes the arguments of a delivery by a name that the text computes, which is the stated premise. `j_safe_buffer`, `j_record`, `j_symbols`, `j_all_later`, `j_own_class`, `j_retry_changed`, `m_around_action`, `m_own_class`, `m_own_class_instance`, `m_preview`, and `m_with_kept` have a type that holds the value.
