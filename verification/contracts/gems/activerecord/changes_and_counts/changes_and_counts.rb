# frozen_string_literal: true

# The contract of what a record says it changed, and of a count asked in
# SQL: changes, previous_changes, and saved_changes give a Hash, and
# count_by_sql gives an Integer. README.md beside this file says what it
# stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; changes_and_counts_conformance.rb runs
# them on the bundle's own Active Record.

require_relative "../../../contract"

module Contracts
  class ChangesAndCounts < Contract
    about "changes, previous_changes, and saved_changes of a record give a Hash, and count_by_sql of a model gives an Integer."

    DIRTY = "ActiveModel::Dirty"
    TRACKER = "ActiveModel::AttributeMutationTracker#changes"
    NONE = "ActiveModel::NullMutationTracker#changes"
    stands_on "activemodel",
      "lib/active_model/dirty.rb" => [
        "ActiveModel::Dirty#changes: mutations_from_database.changes",
        "ActiveModel::Dirty#previous_changes: mutations_before_last_save.changes",
        "ActiveModel::Dirty#mutations_from_database: @mutations_from_database ||= if defined?(@attributes)",
        "ActiveModel::Dirty#mutations_from_database: ActiveModel::AttributeMutationTracker.new(@attributes)",
        "ActiveModel::Dirty#mutations_from_database: ActiveModel::ForcedMutationTracker.new(self)",
        "ActiveModel::Dirty#mutations_before_last_save: @mutations_before_last_save ||= ActiveModel::NullMutationTracker.instance",
        "ActiveModel::Dirty#changes_applied: @mutations_before_last_save = mutations_from_database",
        "ActiveModel::Dirty#clear_changes_information: @mutations_before_last_save = nil",
        "ActiveModel::Dirty#init_internals: @mutations_before_last_save = nil",
        "ActiveModel::Dirty#initialize_dup: @mutations_from_database = nil"
      ],
      "lib/active_model/attribute_mutation_tracker.rb" => [
        ["ActiveModel::AttributeMutationTracker#changes: attr_names.each_with_object(ActiveSupport::HashWithIndifferentAccess.new) do |attr_name, result|", "ActiveModel::AttributeMutationTracker#changes: attr_names.each_with_object({}.with_indifferent_access) do |attr_name, result|"],
        "ActiveModel::NullMutationTracker#changes: {}"
      ]
    AR_DIRTY = "ActiveRecord::AttributeMethods::Dirty"
    stands_on "activerecord",
      "lib/active_record/attribute_methods/dirty.rb" => [
        "ActiveRecord::AttributeMethods::Dirty#saved_changes: mutations_before_last_save.changes",
        "ActiveRecord::AttributeMethods::Dirty#reload: @mutations_before_last_save = nil",
        "ActiveRecord::AttributeMethods::Dirty#init_internals: @mutations_before_last_save = nil"
      ],
      "lib/active_record/persistence.rb" => ["ActiveRecord::Persistence#becomes: becoming.instance_variable_set(:@mutations_from_database, @mutations_from_database ||= nil)"],
      "lib/active_record/transactions.rb" => ["ActiveRecord::Transactions#restore_transaction_record_state: @mutations_before_last_save = nil"],
      # Rails 8.2 reads the statement by another method first.
      "lib/active_record/querying.rb" => [
        ["ActiveRecord::Querying#count_by_sql: c.select_value(sanitize_sql(sql), \"\#{name} Count\").to_i",
          "ActiveRecord::Querying#count_by_sql: c.select_value(_sql_for_find(sql), \"\#{name} Count\").to_i"]
      ],
      "lib/active_record/connection_handling.rb" => [
        "ActiveRecord::ConnectionHandling#with_connection: connection_pool.with_connection(prevent_permanent_checkout: prevent_permanent_checkout, &block)"
      ],
      "lib/active_record/connection_adapters/abstract/connection_pool.rb" => [
        "ActiveRecord::ConnectionAdapters::ConnectionPool#with_connection: yield lease.connection",
        ["ActiveRecord::ConnectionAdapters::ConnectionPool#with_connection: yield lease.connection = checkout",
          "ActiveRecord::ConnectionAdapters::ConnectionPool#with_connection: lease = checkout_lease(lease)"]
      ]
    at_run_time "@mutations_from_database and @mutations_before_last_save", guarded: "the methods of by: are every one of the two gems that writes either, each with a tracker " \
      "of Active Model or nil. A write of the app's, by name or by a name its text does not give, takes the types away."
    at_run_time "the value the statement gives", free: "to_i of what a database gives is an Integer, or the value has no to_i and the call raises. A to_i that a text of the app defines takes the type away."
    observed_by "changes_and_counts_conformance"
    assumes "no gem gives what an adapter reads from the database a to_i that gives another class"

    WRITERS = [*%w[mutations_from_database mutations_before_last_save changes_applied clear_changes_information init_internals initialize_dup].map { "#{DIRTY}##{_1}" },
      "#{AR_DIRTY}#init_internals", "ActiveRecord::Transactions#restore_transaction_record_state", "ActiveRecord::Persistence#becomes"].freeze
    HASH = "() -> ::Hash[untyped, untyped]"
    # Which hash it is, one with indifferent access or a plain empty one,
    # depends on whether the record was saved, so the type is Ruby's Hash.
    { "#{DIRTY}#changes" => "from_database", "#{DIRTY}#previous_changes" => "before_last_save", "#{AR_DIRTY}#saved_changes" => "before_last_save" }.each do |method, tracker|
      gives method, HASH, by: [method, *WRITERS, TRACKER, NONE], writers_by: ["#{AR_DIRTY}#reload"], calls: ["#{DIRTY}#mutations_#{tracker}", TRACKER, NONE],
        variables: %w[@mutations_from_database @mutations_before_last_save]
    end
    gives "ActiveRecord::Querying#count_by_sql", "(untyped sql) -> ::Integer",
      by: ["ActiveRecord::Querying#count_by_sql", "ActiveRecord::ConnectionHandling#with_connection", "ActiveRecord::ConnectionAdapters::ConnectionPool#with_connection"],
      calls: ["ActiveRecord::ConnectionHandling#with_connection"], kept_names: ["to_i"]

    # The class of what each call of the conformance gave.
    SEEN = { "changes_of_a_new_record" => "tracked", "changes_of_a_saved_record" => "tracked", "previous_changes_of_a_new_record" => "plain", "previous_changes_after_a_save" => "tracked",
             "saved_changes_after_a_save" => "tracked", "saved_changes_after_a_reload" => "plain", "count_by_sql" => "integer", "count_by_sql_of_a_text" => "integer", "count_by_sql_of_no_row" => "integer" }.freeze

    def self.write(page)
      page.observed(classes: SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("classes")
      lean.decide "agrees", lean.list(SEEN.keys.map { |call| lean.tuple(lean.string(call), lean.tag(seen.fetch(call))) }),
        about: "Each hash of changes was a Hash, tracked or empty, and each count an Integer."
    end

    def self.examples(_probe, _report) = nil
  end
end
