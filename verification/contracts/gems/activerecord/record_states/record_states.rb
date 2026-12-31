# frozen_string_literal: true

# The contract of the questions about a record's own state: new_record?,
# previously_new_record?, previously_persisted?, destroyed?, persisted?,
# readonly?, and marked_for_destruction? give true or false. README.md
# beside this file says what it stands on.
#
# Boundary: this file writes signatures and names what the conformance
# must see. It loads no gem of the application;
# record_states_conformance.rb does.

require_relative "../../../contract"

module Contracts
  class RecordStates < Contract
    about "The state of a record: new_record?, previously_new_record?, previously_persisted?, destroyed?, persisted?, readonly?, and marked_for_destruction? give true or false, never nil."
    after "core_ext"

    CORE = "ActiveRecord::Core"
    PERSISTENCE = "ActiveRecord::Persistence"
    TRANSACTIONS = "ActiveRecord::Transactions"
    AUTOSAVE = "ActiveRecord::AutosaveAssociation"

    # Each write puts a literal there, or what another of these variables
    # held.
    stands_on "activerecord",
      "lib/active_record/core.rb" => [
        "ActiveRecord::Core#initialize: @new_record = true",
        "ActiveRecord::Core#init_with_attributes: @new_record = new_record",
        "ActiveRecord::Core#init_with: init_with_attributes(attributes, coder[\"new_record\"], &block)",
        "ActiveRecord::Core#initialize_dup: @new_record               = true",
        "ActiveRecord::Core#init_internals: @destroyed                = false",
        "ActiveRecord::Core#readonly!: @readonly = true",
        "ActiveRecord::Core#readonly?: @readonly"
      ],
      "lib/active_record/persistence.rb" => [
        "ActiveRecord::Persistence#new_record?: @new_record",
        "ActiveRecord::Persistence#previously_new_record?: @previously_new_record",
        "ActiveRecord::Persistence#previously_persisted?: !new_record? && destroyed?",
        "ActiveRecord::Persistence#destroyed?: @destroyed",
        "ActiveRecord::Persistence#persisted?: !(@new_record || @destroyed)",
        "ActiveRecord::Persistence#delete: @destroyed = true",
        "ActiveRecord::Persistence#destroy: @destroyed = true",
        "ActiveRecord::Persistence#becomes: becoming.instance_variable_set(:@new_record, new_record?)",
        "ActiveRecord::Persistence#reload: @new_record = false",
        "ActiveRecord::Persistence#init_internals: @previously_new_record = false",
        "ActiveRecord::Persistence#_update_record: @previously_new_record = false",
        "ActiveRecord::Persistence#_create_record: @new_record = false"
      ],
      "lib/active_record/transactions.rb" => [
        "ActiveRecord::Transactions#remember_transaction_record_state: new_record: @new_record,",
        "ActiveRecord::Transactions#restore_transaction_record_state: @new_record = restore_state[:new_record]"
      ],
      "lib/active_record/autosave_association.rb" => [
        "ActiveRecord::AutosaveAssociation#reload: @marked_for_destruction = false",
        "ActiveRecord::AutosaveAssociation#mark_for_destruction: @marked_for_destruction = true",
        "ActiveRecord::AutosaveAssociation#marked_for_destruction?: @marked_for_destruction"
      ]
    at_run_time "coder[\"new_record\"]", assumed: "a record that YAML builds comes from what Active Record's own encode_with wrote, which holds the answer of new_record?"
    at_run_time "@new_record, @destroyed, @previously_new_record, @readonly, @marked_for_destruction",
      assumed: "only Active Record writes the variables that hold a record's state, and it writes true or false in all of them before it gives the record to anyone"
    # It asks each question of a record that is new, saved, updated, read,
    # a dup, reloaded, changed to another class, rolled back, marked,
    # readonly, deleted, and destroyed.
    observed_by "record_states_conformance"
    assumes "no gem writes a record's state variables; the gem withholds the type where a checked file of the application writes one on an object that is not plain"

    TYPE = "() -> bool"
    RESTORED = ["#{TRANSACTIONS}#remember_transaction_record_state", "#{TRANSACTIONS}#restore_transaction_record_state"].freeze
    # The defs that write each variable, beside the one that asks.
    WRITERS = {
      "@new_record" => ["#{CORE}#initialize", "#{CORE}#init_with_attributes", "#{CORE}#init_with", "#{CORE}#initialize_dup", "#{PERSISTENCE}#becomes",
        "#{PERSISTENCE}#reload", "#{PERSISTENCE}#_create_record", *RESTORED],
      "@destroyed" => ["#{CORE}#init_internals", "#{CORE}#initialize_dup", "#{PERSISTENCE}#delete", "#{PERSISTENCE}#destroy", "#{PERSISTENCE}#becomes", *RESTORED],
      "@previously_new_record" => ["#{CORE}#init_internals", "#{CORE}#initialize_dup", "#{PERSISTENCE}#init_internals", "#{PERSISTENCE}#delete", "#{PERSISTENCE}#destroy",
        "#{PERSISTENCE}#becomes", "#{PERSISTENCE}#reload", "#{PERSISTENCE}#_update_record", "#{PERSISTENCE}#_create_record", *RESTORED],
      "@readonly" => ["#{CORE}#init_internals", "#{CORE}#readonly!"],
      "@marked_for_destruction" => ["#{CORE}#init_internals", "#{PERSISTENCE}#becomes", "#{AUTOSAVE}#reload", "#{AUTOSAVE}#mark_for_destruction"]
    }.freeze
    READERS = {
      "#{PERSISTENCE}#new_record?" => "@new_record",
      "#{PERSISTENCE}#destroyed?" => "@destroyed",
      "#{PERSISTENCE}#previously_new_record?" => "@previously_new_record",
      "#{CORE}#readonly?" => "@readonly",
      "#{AUTOSAVE}#marked_for_destruction?" => "@marked_for_destruction"
    }.freeze
    # A record has nil in each variable until these have run, so a class of
    # the app with one of its own, which may leave out super or ask first,
    # gives no type. becomes copies the answers of the methods to a record
    # of another class.
    FIRST = "#{CORE}#initialize"
    COPIED = { "@new_record" => "#{PERSISTENCE}#new_record?", "@previously_new_record" => "#{PERSISTENCE}#previously_new_record?",
               "@destroyed" => "#{PERSISTENCE}#destroyed?", "@marked_for_destruction" => "#{AUTOSAVE}#marked_for_destruction?" }.freeze
    # What else builds a record: only Active Record has methods of the
    # first two names, and the rest build an object from data.
    BUILDERS = %w[init_internals init_with_attributes init_with encode_with marshal_load marshal_dump].freeze
    # A caller of either says itself what new_record? gives.
    FILLERS = %w[init_with_attributes init_with].freeze
    READERS.each do |reader, variable|
      reloads, by = WRITERS.fetch(variable).partition { _1.end_with?("#reload") }
      gives reader, TYPE, by: [reader, FIRST, *by].uniq, writers_by: reloads, keeps: variable, calls: [FIRST, *COPIED[variable]], kept_names: BUILDERS,
        writers: variable == "@new_record" ? FILLERS : []
    end
    # Ruby sends ! to the first truthy flag or to @destroyed. A foreign
    # value stored in either slot can answer with something other than bool.
    gives "#{PERSISTENCE}#persisted?", TYPE,
      by: ["#{PERSISTENCE}#persisted?", *COPIED.values_at("@new_record", "@destroyed"), *WRITERS.fetch("@new_record"), *WRITERS.fetch("@destroyed")].uniq,
      keeps: "@new_record", variables: ["@destroyed"], writers: FILLERS,
      calls: [FIRST, *COPIED.values_at("@new_record", "@destroyed")], kept_names: BUILDERS,
      core: ["TrueClass#!", "FalseClass#!", "NilClass#!"]
    # It gives false, or what destroyed? gives.
    gives "#{PERSISTENCE}#previously_persisted?", TYPE,
      by: ["#{PERSISTENCE}#previously_persisted?", "#{PERSISTENCE}#new_record?", "#{PERSISTENCE}#destroyed?", FIRST, *WRITERS.fetch("@destroyed")], keeps: "@destroyed",
      calls: [FIRST, *COPIED.values_at("@new_record", "@destroyed")], kept_names: BUILDERS

    # The questions in the order the conformance asks them.
    QUESTIONS = %w[new_record? destroyed? previously_new_record? readonly? marked_for_destruction? persisted? previously_persisted?].freeze
    OWNERS = [*READERS.keys, "#{PERSISTENCE}#persisted?", "#{PERSISTENCE}#previously_persisted?"].to_h { _1.split("#").reverse }.freeze
    # What the conformance must see of a record at each step, one letter a
    # question.
    SEEN = {
      "new" => "tffffff", "saved" => "fftfftf", "updated" => "ffffftf", "read" => "ffffftf", "dup" => "tffffff",
      "reloaded" => "ffffftf", "becomes" => "ffffftf", "rolled back" => "tffffff", "marked" => "ffffttf",
      "readonly" => "ffftftf", "deleted" => "ftfffft", "destroyed" => "ftfffft", "from yaml" => "tffffff"
    }.freeze

    def self.write(page)
      page.observed(steps: SEEN)
      OWNERS.group_by { _2 }.each do |owner, questions|
        page.add("module ::#{owner}\n#{questions.map { |name, _| "  def #{name}: #{TYPE}\n" }.join}end\n")
      end
    end

    # RecordStates.lean holds the answers of each step to the model of the
    # writers, and the written returns to bool.
    def self.certify(lean, report, signatures)
      steps = report.fetch("observations").fetch("steps").map { |step, answers| lean.tuple(lean.string(step), lean.list(answers.chars.map { _1 == "t" ? "true" : "false" })) }
      written = QUESTIONS.map { lean.string(signatures.returns(OWNERS.fetch(_1), _1).to_s) }
      lean.decide "agrees", lean.list(steps), lean.list(written), about: "each question gave what the writers leave at each step, and the written returns are bool."
    end

    def self.examples(probe, _report)
      record = "::ActiveRecord::Persistence"
      probe.accepts "record.new_record?", record:, as: "bool"
      probe.accepts "record.persisted? ? 1 : 2", record:, as: "::Integer"
      probe.refuses "record.new_record?", record:, as: "nil"
      probe.refuses "record.destroyed?(1)", record:, as: "bool", because: "Ruby::UnexpectedPositionalArgument"
    end
  end
end
