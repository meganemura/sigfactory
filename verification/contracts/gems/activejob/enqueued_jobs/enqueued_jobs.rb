# frozen_string_literal: true

# The contract of the calls that hand a job to its queue:
# `SomeJob.perform_later(...)`, `SomeJob.set(...).perform_later(...)`,
# and `job.enqueue` give the job, or false where no adapter took it.
# README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and reads what
# the conformance saw. It loads no gem; enqueued_jobs_conformance.rb runs
# the calls on the bundle's own Active Job.

require_relative "../../../contract"

module Contracts
  class EnqueuedJobs < Contract
    about "perform_later and enqueue give the job, an object of the class they were called on, or false where a callback or the adapter kept it off its queue."
    after "reader_expressions"

    stands_on "activejob",
      "lib/active_job/enqueuing.rb" => [
        "ActiveJob::Enqueuing::ClassMethods#perform_later: job = job_or_instantiate(...)",
        "ActiveJob::Enqueuing::ClassMethods#perform_later: enqueue_result = job.enqueue",
        "ActiveJob::Enqueuing::ClassMethods#perform_later: enqueue_result",
        ["ActiveJob::Enqueuing::ClassMethods#job_or_instantiate: args.first.is_a?(self) ? args.first : new(*args)",
          "ActiveJob::Enqueuing::ClassMethods#job_or_instantiate: args.first.is_a?(self) ? args.first : new(*args, **kwargs)"],
        "ActiveJob::Enqueuing#enqueue: if successfully_enqueued?",
        "ActiveJob::Enqueuing#enqueue: self",
        "ActiveJob::Enqueuing#enqueue: false"
      ],
      "lib/active_job/core.rb" => ["ActiveJob::Core::ClassMethods#set: ConfiguredJob.new(self, options)"],
      "lib/active_job/configured_job.rb" => [
        "ActiveJob::ConfiguredJob#initialize: @job_class = job_class",
        [["ActiveJob::ConfiguredJob#perform_later: job = @job_class.new(...)",
          "ActiveJob::ConfiguredJob#perform_later: enqueue_result = job.enqueue(@options)",
          "ActiveJob::ConfiguredJob#perform_later: enqueue_result"],
         ["ActiveJob::ConfiguredJob#perform_later: @job_class.new(...).enqueue @options"]]
      ]
    at_run_time "the enqueue callbacks of the job's class", free: "a callback that halts leaves the job with no enqueue, so the call gives false, which the type names; no callback's value is given"
    at_run_time "the queue adapter", free: "what the adapter gives is dropped: a job it took is given back, and one it refused with an EnqueueError makes false"
    at_run_time "enqueue_after_transaction_commit of the job's class",
      free: "it holds the job until the transaction commits and marks it as enqueued, so the call gives the job"
    at_run_time "@job_class of a configured job", free: "set gives each configured job the class it was called on, and the type names the class of every job, ActiveJob::Base"
    observed_by "enqueued_jobs_conformance"
    assumes "no code of the app makes an ActiveJob::ConfiguredJob for a class that is no job"

    OPTIONS = "(?untyped options)"
    BLOCK = "?{ (%s) -> untyped }"
    ENQUEUE = "#{OPTIONS} -> (self | false)".freeze
    LATER = "(*untyped, **untyped) #{format(BLOCK, "instance")} -> (instance | false)".freeze
    CONFIGURED = "(*untyped, **untyped) #{format(BLOCK, "::ActiveJob::Base")} -> (::ActiveJob::Base | false)".freeze
    ON_A_JOB = "ActiveJob::Enqueuing#enqueue"
    INSTANTIATE = "ActiveJob::Enqueuing::ClassMethods#job_or_instantiate"

    # A job class that answers one of the names in calls: with a def of
    # its own can give any value, so each type is closed over them. One that
    # answers new gives any object to the queue, so Ruby's own must make
    # each job (makes:).
    JOB = "ActiveJob::Base"
    # An argument that says it is a job is taken for one.
    ASKED = "is_a?"
    gives ON_A_JOB, ENQUEUE, by: [ON_A_JOB], closed: true
    gives "ActiveJob::Enqueuing::ClassMethods#perform_later", LATER, by: ["ActiveJob::Enqueuing::ClassMethods#perform_later", INSTANTIATE, ON_A_JOB],
      calls: [INSTANTIATE, ON_A_JOB], closed: true, makes: JOB, kept_names: ASKED
    gives "ActiveJob::Core::ClassMethods#set", "#{OPTIONS} -> ::ActiveJob::ConfiguredJob", by: ["ActiveJob::Core::ClassMethods#set"], closed: true,
      makes: "ActiveJob::ConfiguredJob"
    gives "ActiveJob::ConfiguredJob#perform_later", CONFIGURED, by: ["ActiveJob::ConfiguredJob#perform_later", "ActiveJob::ConfiguredJob#initialize", ON_A_JOB],
      calls: [ON_A_JOB], closed: true, makes: JOB, kept_names: ASKED

    # What each call gave, by how the job fared: the job itself, or false.
    ENDINGS = { "taken" => "job", "refused" => "false", "halted" => "false", "held" => "job", "given" => "job",
                "configured" => "job", "configured_refused" => "false", "enqueued" => "job", "enqueued_refused" => "false" }.freeze
    # The ending of the model that each row of the conformance runs.
    MODEL = { "taken" => "taken", "refused" => "refused", "halted" => "halted", "held" => "held", "given" => "taken",
              "configured" => "taken", "configured_refused" => "refused", "enqueued" => "taken", "enqueued_refused" => "refused" }.freeze
    VALUES = { "job" => ".job", "false" => ".falseValue" }.freeze

    def self.write(page)
      page.observed(endings: ENDINGS)
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("endings")
      rows = MODEL.map { |name, ending| lean.tuple(lean.tag(ending), VALUES.fetch(seen.fetch(name), ".other")) }
      lean.decide "agrees", lean.list(rows), about: "Each call gave the job its queue took or holds, and false for a job that was refused or halted."
    end

    def self.examples(_probe, _report) = nil
  end
end
