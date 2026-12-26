# frozen_string_literal: true

# Hands jobs to their queues on the bundle's own Active Job, with Active
# Record loaded and its transaction hook included as the Rails
# initializer includes it, in a database in memory of its own: a job the
# adapter takes, one it refuses with an EnqueueError, one whose callback
# halts, one held until a transaction commits, and a job handed over
# whole, by perform_later, by a configured job, and by enqueue. It hands
# the contract what each call gave. It loads no application.

require_relative "../../../conformance"

Contracts::Conformance.run("enqueued_jobs", application: false, plan: :required) do |check|
  require "active_record"
  require "active_job"

  ActiveJob::Base.include(ActiveJob::EnqueueAfterTransactionCommit)
  ActiveJob::Base.logger = Logger.new(nil)
  ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")

  # What an adapter gives is dropped, so this one gives a value that is
  # neither a job nor false.
  adapter = Class.new(ActiveJob::QueueAdapters::AbstractAdapter) do
    def self.name = "EnqueuedJobsAdapter"

    def enqueue(job)
      raise ActiveJob::EnqueueError, "refused" if job.arguments == ["refuse"]
      :taken
    end

    def enqueue_at(job, _timestamp) = enqueue(job)
  end.new
  job = Class.new(ActiveJob::Base) do
    def self.name = "EnqueuedJob"
    def perform(*) = nil
  end
  job.queue_adapter = adapter
  halted = Class.new(job) do
    def self.name = "EnqueuedJobHalted"
    before_enqueue { throw :abort }
  end
  held = Class.new(job) do
    def self.name = "EnqueuedJobHeld"
    self.enqueue_after_transaction_commit = true
  end

  root = Gem.loaded_specs.fetch("activejob").full_gem_path
  { "a job class answers perform_later" => [job.method(:perform_later), "enqueuing"],
    "a job class answers job_or_instantiate" => [job.method(:job_or_instantiate), "enqueuing"],
    "a job class answers set" => [job.method(:set), "core"],
    "a job answers enqueue" => [job.instance_method(:enqueue), "enqueuing"],
    "a configured job answers perform_later" => [job.set.method(:perform_later), "configured_job"] }.each do |claim, (method, file)|
    check.holds("#{claim} with the def of the locked file") { method.source_location&.first == File.join(root, "lib/active_job/#{file}.rb") }
  end

  endings = {}
  saw = lambda do |label, made, value|
    endings[label] = if value.is_a?(made) then "job" elsif value == false then "false" else value.class.name end
  end
  check.observing do
    saw.("taken", job, job.perform_later("take", option: 1))
    saw.("refused", job, job.perform_later("refuse"))
    saw.("halted", halted, halted.perform_later("take"))
    ActiveRecord::Base.transaction { saw.("held", held, held.perform_later("take")) }
    whole = halted.new("take")
    check.holds("a job handed over whole is the one that is enqueued") { job.perform_later(whole) == false && whole.enqueue_error.nil? }
    given = held.new("take")
    saw.("given", held, job.perform_later(given))
    check.holds("the job given back is the one handed over") { job.perform_later(given).equal?(given) }
    saw.("configured", job, job.set(wait: 60).perform_later("take"))
    saw.("configured_refused", job, job.set(queue: "slow").perform_later("refuse"))
    saw.("enqueued", job, job.new("take").enqueue)
    saw.("enqueued_refused", job, job.new("refuse").enqueue(priority: 1))
    yielded = nil
    result = job.perform_later("refuse") { yielded = _1 }
    check.holds("the block gets the job, and the call gives false whatever the block gives") { yielded.instance_of?(job) && result == false }
  end
  check.holds("set gives a configured job") { job.set(wait: 60).instance_of?(ActiveJob::ConfiguredJob) }
  check.saw(endings:)
end
