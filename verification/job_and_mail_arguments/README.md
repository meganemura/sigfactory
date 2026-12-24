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

At commit d0505ec133835579ba4e4dcf2180d7c00df0b68e with scarp, the 12 wrong forms above are untyped, and the 14 forms that keep a type are the right ones, the controls `j_none` and `m_none`, and `m_message_args`.

`around_forms.rb` writes 70 more forms in the same way, around the checks that closed the 12. At d0505ec1 43 are untyped, 5 have a type that holds the value (`j_base_class`, `j_extended`, `j_plain_call`, `j_record_loaded`, `m_bang`), `m_message_values` stands under the stated premise, and 21 are wrong:

- A change of Rails' part after the boot, in a method of the app: `j_base_late`, `j_reader_late`, `j_reader_late_def`, `j_locator_late`, `j_record_late`, `m_base_late`, `m_process_late`, `m_job_late`.
- A bare `perform_later` or `packed` in a method of `Class`, `Kernel`, or a module that `Module` includes: `j_class_of_classes`, `j_kernel`, `j_module_of_classes`, `m_kernel`.
- `new("wide").enqueue` in a block that the job runs on itself: `j_own_block_new`, `j_own_block_class`.
- The name `perform` handed on by `delegate`, `inject`, `to_enum`, and `:perform.to_proc`: `j_delegated`, `j_name_folded`, `j_name_enum`, `j_name_proc`.
- The list taken from `instance_values`: `j_values_key`, `j_values_fetch`, `j_values_each`.

`late_forms.rb` writes 46 more, around what counts as a change after the boot. At commit c7845975e13926a68fe9906914d511cb1ba1103d with scarp, 23 are untyped, `m_def_on_class` has a type that holds the value, 8 reach the class with no constant (`j_above_*`, `j_record_above_late`), which is the stated premise on a library's values, and 14 are wrong:

- Rails' class under another constant that the boot sets: `j_held_constant`, `j_held_top`, `j_held_arguments`, `j_held_arguments_block`, `j_held_record`.
- Code that is taken for the boot and runs later: a block of the app's own `configure`, `setup`, or `each`, a load hook of the app's own, and a file below `config/` that a method loads (`j_configure_later`, `j_setup_later`, `j_each_later`, `j_hook_later`, `j_loaded_later`).
- `ActiveRecord::Relation.prepend` in a method: `j_relation_late`.
- `Module.include(*[Widens])`: `j_roots_splat`.
- `job.with(arguments: ["wide"]) { ... }`: `j_with_attributes`, `j_with_self`.

At commit 44be80fa83c81e18ee5e358c2a00f17544b95711 the 14 are untyped. `loosened_forms.rb` writes 22 more, around the changes that this commit leaves out as harmless. With scarp 6 are untyped, `j_record_plain` is the record control, 6 have a type that holds the value (`j_argument_read_above`, `j_record_aliased`, `j_record_cached`, `j_record_discriminate`, `j_record_instantiate`, `j_record_scoped` give back the plain value), and 9 are wrong:

- A class that a call makes below a mailer hands other arguments on: `m_made_super`, `m_made_include`. The same for a job is untyped.
- A record is found by the name of its class: `j_record_class_name`, `j_record_class`, and `def self.to_s` in the model, `j_written_to_s`.
- A file of the boot that a method loads again: `j_booted_again`.
- A later change of `relation`, `allocate`, or `instantiate_instance_of` of the model, which changes every finder and not the job alone: `j_record_relation`, `j_record_allocate`, `j_record_instance_of`.

A record that `create!` has just given has no type on the way through a job in these shops, so a form about records reads one back (`Tag2.last!`).

`single_object_forms.rb` writes 12 forms for a def on one object, as `class << job` and as `def job.go`, and a schema. At commit 70f24f3bf5eed46cc5d8325b8fac64973160d2ef with scarp 4 are wrong: a def that changes the job's list, `def job.go = @arguments = ["wide"]` and `def job.go = arguments.replace(["wide"])`, in both spellings (`j_on_written`, `j_on_list`, `j_opened_written`, `j_opened_list`). A def named `perform` that calls `super` is untyped, a def that calls `perform("wide")` is counted, and the schema's calls are.

`computed_on_object.rb` writes 6 forms for a def on the class of a job that no text names. At commit 8b1c05ebde8104921c2d2bee5bad5e1a16610859 with scarp 2 are wrong: a def that sends a computed name to self, `def widen(any) = public_send(any, "wide")` (`j_computed_name`) and `send("perform_#{any}", "wide")` (`j_computed_text`). A block handed to such a def, a block given to `instance_exec`, and the same send from outside are untyped, and `def weigh = 1` stays typed.
