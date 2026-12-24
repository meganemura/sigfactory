# frozen_string_literal: true

# Prove that a job's perform gets the arguments of the call that names the
# job: as they came by perform_now, and as Active Job gives them back by
# perform_later, with keywords as keywords, a list as a new list of what
# its elements give, and each plain value and record as the contract on
# delivered arguments says. What a block around perform writes into the arguments is
# what perform gets. Signatures then counts such a call as a call of
# perform (Performed). README.md beside this file says what it stands on.
#
# Boundary: this file reads what the conformance saw. It writes no
# signature and reads no app code.
require_relative "../../../contract"

module Contracts
  class JobArguments < Contract
    about "A job's perform gets the arguments of perform_now, perform_later, or new as they were written, with keywords as keywords and a list as a list, each through Active Job's own form where the job waits in a queue."
    after "delivered_arguments"
    stands_on "activejob",
      "lib/active_job/core.rb" => [
        "ActiveJob::Core::ClassMethods#deserialize: job.deserialize(job_data)",
        "ActiveJob::Core::ClassMethods#set: ConfiguredJob.new(self, options)",
        "ActiveJob::Core#initialize: @arguments  = arguments",
        "ActiveJob::Core#serialize: \"arguments\"  => serialize_arguments_if_needed(arguments),",
        "ActiveJob::Core#deserialize: self.serialized_arguments = job_data[\"arguments\"]",
        "ActiveJob::Core#serialize_arguments_if_needed: serialize_arguments(arguments)",
        "ActiveJob::Core#deserialize_arguments_if_needed: @arguments = deserialize_arguments(@serialized_arguments)",
        "ActiveJob::Core#serialize_arguments: Arguments.serialize(arguments)",
        "ActiveJob::Core#deserialize_arguments: Arguments.deserialize(serialized_args)"
      ],
      "lib/active_job/execution.rb" => [
        "ActiveJob::Execution::ClassMethods#perform_now: job_or_instantiate(...).perform_now",
        "ActiveJob::Execution::ClassMethods#execute: job = deserialize(job_data)",
        "ActiveJob::Execution#perform_now: deserialize_arguments_if_needed",
        "ActiveJob::Execution#_perform_job: perform(*arguments)"
      ],
      "lib/active_job/enqueuing.rb" => [
        "ActiveJob::Enqueuing::ClassMethods#perform_later: job = job_or_instantiate(...)",
        [
          ["ActiveJob::Enqueuing::ClassMethods#job_or_instantiate: args.first.is_a?(self) ? args.first : new(*args)"],
          ["ActiveJob::Enqueuing::ClassMethods#job_or_instantiate: args.first.is_a?(self) ? args.first : new(*args, **kwargs)"]
        ]
      ],
      "lib/active_job/configured_job.rb" => [
        "ActiveJob::ConfiguredJob#perform_now: @job_class.new(...).set(@options).perform_now",
        ["ActiveJob::ConfiguredJob#perform_later: job = @job_class.new(...)",
         "ActiveJob::ConfiguredJob#perform_later: @job_class.new(...).enqueue @options"]
      ],
      "lib/active_job/arguments.rb" => [
        "ActiveJob::Arguments#serialize: arguments.map { |argument| serialize_argument(argument) }",
        "ActiveJob::Arguments#deserialize: arguments.map { |argument| deserialize_argument(argument) }",
        "ActiveJob::Arguments#serialize_argument: when nil, true, false, Integer, Float # Types that can hardly be subclassed",
        "ActiveJob::Arguments#serialize_argument: if argument.class == String",
        "ActiveJob::Arguments#serialize_argument: convert_to_global_id_hash(argument)",
        "ActiveJob::Arguments#serialize_argument: argument.map { |arg| serialize_argument(arg) }",
        "ActiveJob::Arguments#serialize_argument: result[aj_hash_key] = symbol_keys",
        "ActiveJob::Arguments#serialize_hash: hash[serialize_hash_key(key)] = serialize_argument(value)",
        "ActiveJob::Arguments#deserialize_argument: when nil, true, false, String, Integer, Float",
        "ActiveJob::Arguments#deserialize_argument: deserialize_global_id argument",
        "ActiveJob::Arguments#deserialize_argument: argument.map { |arg| deserialize_argument(arg) }",
        "ActiveJob::Arguments#deserialize_argument: deserialize_hash(argument)",
        "ActiveJob::Arguments#deserialize_hash: result = Hash.ruby2_keywords_hash(result)",
        "ActiveJob::Arguments#transform_symbol_keys: key.to_sym",
        "ActiveJob::Arguments#convert_to_global_id_hash: { GLOBALID_KEY => argument.to_global_id.to_s }",
        # Rails after 8.1 finds the records of a list together, and raises
        # where one is missing.
        [
          ["ActiveJob::Arguments#serialized_global_id?: hash.size == 1 && hash.include?(GLOBALID_KEY)",
           "ActiveJob::Arguments#deserialize_global_id: GlobalID::Locator.locate hash[GLOBALID_KEY]"],
          ["ActiveJob::Arguments#serialized_global_id?: Hash === argument && argument.size == 1 && argument.include?(GLOBALID_KEY)",
           "ActiveJob::Arguments#deserialize_global_id: GlobalID::Locator.fetch hash[GLOBALID_KEY]",
           "ActiveJob::Arguments#deserialize_global_ids: records = locate_global_ids(gids)",
           "ActiveJob::Arguments#locate_global_ids: GlobalID::Locator.locate_many(gids, ignore_missing: true)"]
        ]
      ],
      "lib/active_job/serializers/symbol_serializer.rb" => [
        "ActiveJob::Serializers::SymbolSerializer#deserialize: argument[\"value\"].to_sym"
      ]
    stands_on "activesupport", "lib/active_support/callbacks.rb" => [
      "ActiveSupport::Callbacks#run_callbacks: env = Filters::Environment.new(self, false, nil)",
      "ActiveSupport::Callbacks#run_callbacks: env.value = !env.halted && (!block_given? || yield)"
    ]
    stands_on "globalid", "lib/global_id/locator.rb" => [
      "GlobalID::Locator::<<self#locate: locator = locator_for(gid)",
      ["GlobalID::Locator::<<self#locator_for: @locators.fetch(normalize_app(gid.app)) { default_locator }", "GlobalID::Locator::<<self#locator_for: @locators.fetch(normalize_app(gid.app)) { DEFAULT_LOCATOR }"],
      "GlobalID::Locator::<<self#fetch: fetch_record(gid, options.except(:only)) or raise RecordNotFound, \"Couldn't find record for \#{gid}\"",
      "GlobalID::Locator::<<self#fetch_record: locator_for(gid).locate_many([gid], options.merge(ignore_missing: true)).first",
      "GlobalID::Locator::<<self#locate_many: locator.locate_many(allowed_gids, options)",
      "GlobalID::Locator::BaseLocator#locate: model_class.find gid.model_id",
      "GlobalID::Locator::BaseLocator#locate_many: records_by_id = records.index_by do |record|",
      "GlobalID::Locator::BaseLocator#find_records: model_class.where(primary_key(model_class) => ids)"
    ]
    at_run_time "each job's methods on the way, the Global ID locators, and the Active Job serializers",
      free: "Reflect reads them from the booted app for each job (delivered_later)"
    at_run_time "the callbacks of a job", free: "one that changes the arguments does so in the app's own text, which Performed reads, and Reflect says which blocks a job runs around its perform every time (runs_around)"
    observed_by "job_arguments_conformance"
    assumes "A model's find and where, where the app does not define them, give records of the model's class",
      "A job that waits in the queue was put there by the code as it is now, and not by an earlier version of it or by hand",
      "A library runs a job of the app, or hands the app the class of one, only through Active Job and with the arguments that the app gave",
      "A library runs an action of a mailer whose class the app's own code keeps to itself only through Action Mailer, with the arguments that the app gave"
    ROAD = "ActiveJob::Execution#perform_now"
    BY = [
      ROAD,
      "ActiveJob::Core::ClassMethods#deserialize",
      "ActiveJob::Core::ClassMethods#set",
      "ActiveJob::Core#initialize",
      "ActiveJob::Core#serialize",
      "ActiveJob::Core#deserialize",
      "ActiveJob::Core#serialize_arguments_if_needed",
      "ActiveJob::Core#deserialize_arguments_if_needed",
      "ActiveJob::Core#serialize_arguments",
      "ActiveJob::Core#deserialize_arguments",
      "ActiveJob::Execution::ClassMethods#perform_now",
      "ActiveJob::Execution::ClassMethods#execute",
      "ActiveJob::Execution#_perform_job",
      "ActiveSupport::Callbacks#run_callbacks",
      "ActiveJob::Enqueuing::ClassMethods#perform_later",
      "ActiveJob::Enqueuing::ClassMethods#job_or_instantiate",
      "ActiveJob::ConfiguredJob#perform_now",
      "ActiveJob::ConfiguredJob#perform_later",
      "ActiveJob::Arguments#serialize",
      "ActiveJob::Arguments#deserialize",
      "ActiveJob::Arguments#serialize_argument",
      "ActiveJob::Arguments#serialize_hash",
      "ActiveJob::Arguments#deserialize_argument",
      "ActiveJob::Arguments#deserialize_hash",
      "ActiveJob::Arguments#transform_symbol_keys",
      "ActiveJob::Arguments#serialized_global_id?",
      "ActiveJob::Arguments#deserialize_global_ids",
      "ActiveJob::Arguments#locate_global_ids",
      "ActiveJob::Arguments#deserialize_global_id",
      "ActiveJob::Arguments#convert_to_global_id_hash",
      "ActiveJob::Serializers::SymbolSerializer#deserialize",
      "GlobalID::Locator::<<self#locate",
      "GlobalID::Locator::<<self#locator_for",
      "GlobalID::Locator::<<self#fetch",
      "GlobalID::Locator::<<self#fetch_record",
      "GlobalID::Locator::<<self#locate_many",
      "GlobalID::Locator::BaseLocator#locate",
      "GlobalID::Locator::BaseLocator#locate_many",
      "GlobalID::Locator::BaseLocator#find_records"
    ].freeze
    forwards ROAD, by: BY

    # What perform got by each way: an Integer, a record, a list of a String
    # and a Symbol, a list of two records, and a keyword.
    GOT = ["Integer", "record", %w[Array String Symbol], %w[Array record record], { "note" => "Symbol" }].freeze
    SEEN = %w[perform_now perform_later set_perform_now set_perform_later new_enqueue written_perform_now written_perform_later].to_h { [_1, GOT] }.freeze

    # Lean holds what the conformance saw to the model: each way gave
    # perform the same shape.
    def self.certify(lean, report, _signatures)
      ways = report.fetch("observations").fetch("ways")
      lean.decide "agrees", lean.list(SEEN.keys.map { |way| lean.tag(ways[way] == GOT ? "as_modelled" : "other") }),
        about: "Each way to run a job gave its perform the arguments the model gives it."
    end

    def self.write(page)
      page.observed(ways: SEEN)
    end
  end
end
