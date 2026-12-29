# frozen_string_literal: true

# The contract of the callbacks around a save and a destroy: self in a
# method and in a block, which of them run and in what order, and what
# stops the write. README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It writes no signature and gives the gem no type:
# ../record_callbacks types the blocks of after_create and after_destroy.
# It loads no gem; callback_runs_conformance.rb runs the callbacks.

require_relative "../../../contract"

module Contracts
  class CallbackRuns < Contract
    about "A callback runs with the record as self; throw :abort before the write stops it and gives false, false stops nothing, and a _commit callback runs after the commit of its own kind of write, once for all writes of a record in one transaction."
    after "record_callbacks"

    stands_on "activesupport",
      "lib/active_support/callbacks.rb" => [
        "ActiveSupport::Callbacks#run_callbacks: env.value = !env.halted && (!block_given? || yield)",
        "ActiveSupport::Callbacks::CallTemplate::MethodCall#make_lambda: target.send(@method_name, &block)",
        "ActiveSupport::Callbacks::CallTemplate::InstanceExec0#make_lambda: target.instance_exec(&@override_block)",
        "ActiveSupport::Callbacks::CallTemplate::InstanceExec1#make_lambda: target.instance_exec(target, &@override_block)"
      ]
    stands_on "activemodel",
      "lib/active_model/callbacks.rb" => [
        "ActiveModel::Callbacks#define_model_callbacks: skip_after_callbacks_if_terminated: true,"
      ],
      "lib/active_model/validations/callbacks.rb" => [
        "ActiveModel::Validations::Callbacks::ClassMethods#before_validation: set_callback(:validation, :before, *args, options, &block)",
        "ActiveModel::Validations::Callbacks#run_validations!: _run_validation_callbacks { super }"
      ]
    stands_on "activerecord",
      "lib/active_record/callbacks.rb" => [
        "ActiveRecord::Callbacks#create_or_update: _run_save_callbacks { super }",
        "ActiveRecord::Callbacks#_create_record: _run_create_callbacks { super }",
        "ActiveRecord::Callbacks#_update_record: _run_update_callbacks { record_update_timestamps { super } }",
        "ActiveRecord::Callbacks#destroy: _run_destroy_callbacks { super }"
      ],
      "lib/active_record/transactions.rb" => [
        "ActiveRecord::Transactions::ClassMethods#after_create_commit: set_options_for_callbacks!(:after, args, on: :create)",
        "ActiveRecord::Transactions::ClassMethods#after_update_commit: set_options_for_callbacks!(:after, args, on: :update)",
        "ActiveRecord::Transactions::ClassMethods#after_destroy_commit: set_options_for_callbacks!(:after, args, on: :destroy)",
        "ActiveRecord::Transactions#committed!: _run_commit_callbacks",
        "ActiveRecord::Transactions#save: with_transaction_returning_status { super }",
        "ActiveRecord::Transactions#destroy: with_transaction_returning_status { super }"
      ]
    at_run_time "the callback chain", free: "the model takes the callbacks of a class as they stand; a callback whose if: or unless: does not hold does not run"
    at_run_time "the transaction around the write", guarded: "the _commit callbacks of a write in an open transaction wait for the outer commit, and a destroy in a savepoint that rolls back can leave its mark on a record that was created around it; the conformance holds both, and the model has neither"
    observed_by "callback_runs_conformance"

    STEPS = {
      "before_validation" => "beforeValidation", "before_save" => "beforeSave", "before_create" => "beforeCreate", "before_update" => "beforeUpdate", "before_destroy" => "beforeDestroy",
      "after_create" => "afterCreate", "after_update" => "afterUpdate", "after_save" => "afterSave", "after_destroy" => "afterDestroy",
      "after_create_commit" => "afterCreateCommit", "after_update_commit" => "afterUpdateCommit", "after_destroy_commit" => "afterDestroyCommit"
    }.freeze
    CREATED = %w[before_validation before_save before_create after_create after_save after_create_commit].freeze
    UPDATED = %w[before_validation before_save before_update after_update after_save after_update_commit].freeze
    DESTROYED = %w[before_destroy after_destroy after_destroy_commit].freeze

    # What self was in each hook, by the form of the callback; and for each
    # write the callbacks that ran, whether the row was written, and what
    # the call gave: with nothing in the way, with each callback giving
    # false, and with each one throwing :abort.
    SEEN = {
      results: {
        "self" => STEPS.keys.to_h { |hook| [hook, { "method" => "record", "block" => "record", "block with a parameter" => "record" }] },
        "quiet" => { "create" => [CREATED, true, "true"], "update" => [UPDATED, true, "true"], "destroy" => [DESTROYED, true, "record"] },
        "false" => {
          "create" => CREATED.to_h { |hook| [hook, [CREATED, true, "true"]] },
          "update" => UPDATED.to_h { |hook| [hook, [UPDATED, true, "true"]] },
          "destroy" => DESTROYED.to_h { |hook| [hook, [DESTROYED, true, "record"]] }
        },
        "abort" => { "create" => CREATED, "update" => UPDATED, "destroy" => DESTROYED }.transform_values do |hooks|
          hooks.each_with_index.to_h do |hook, at|
            ended = hook.start_with?("before") ? [false, "false"] : [hook.end_with?("commit"), "raised"]
            [hook, [hooks.first(at + 1), *ended]]
          end
        end
      }
    }.freeze
    FORMS = { "method" => "method", "block" => "block", "block with a parameter" => "blockWithParameter" }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      results = report.fetch("observations").fetch("results")
      selves = STEPS.keys.product(FORMS.keys).map do |hook, form|
        lean.tuple(lean.tag(STEPS.fetch(hook)), lean.tag(FORMS.fetch(form)), lean.tag(results.fetch("self").fetch(hook).fetch(form) == "record" ? "record" : "other"))
      end
      lean.decide "runsOn", lean.list(selves), about: "Each form of each callback ran with the record as self."
      writes = { "create" => CREATED, "update" => UPDATED, "destroy" => DESTROYED }
      rows = writes.keys.map { |write| row(lean, write, "none", results.fetch("quiet").fetch(write)) }
      { "false" => "false", "abort" => "true" }.each do |doing, aborts|
        writes.each do |write, hooks|
          hooks.each { |hook| rows << row(lean, write, "(some (.#{STEPS.fetch(hook)}, #{aborts}))", results.fetch(doing).fetch(write).fetch(hook)) }
        end
      end
      lean.decide "agrees", lean.list(rows), about: "The callbacks ran in the model's order, and only an abort stopped a write."
    end

    def self.row(lean, write, odd, seen)
      ran, written, gave = seen
      gave = %w[true record].include?(gave) ? "done" : { "false" => "refused" }.fetch(gave, gave)
      lean.tuple(lean.tag(write), odd, lean.list(ran.map { lean.tag(STEPS.fetch(_1)) }), { true => true, false => false }.fetch(written), lean.tag(gave))
    end
    private_class_method :row

    def self.examples(_probe, _report) = nil
  end
end
