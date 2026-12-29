# frozen_string_literal: true

# Runs jobs of its own at once, each with another ending, and reads the
# queue of jobs whose class was given a name, a block, or nothing, without
# a prefix and with one. It hands the contract what each gave. It loads no
# application, and its adapter keeps what it is handed.

require_relative "../../../conformance"

class SigfactoryTrouble < StandardError; end

Contracts::Conformance.run("performed_jobs", application: false, plan: :required) do |check|
  require "active_job"

  ActiveJob::Base.logger = nil
  adapter = Class.new do
    def self.name = "SigfactoryKeptAdapter"
    def kept = @kept ||= []
    def enqueue(job) = kept << job
    def enqueue_at(job, _at) = kept << job
  end.new
  # A handler finds its error by the name of the class.
  trouble = SigfactoryTrouble
  made = lambda do |&body|
    Class.new(ActiveJob::Base) do
      def self.name = "SigfactoryPerformedJob"
      self.queue_adapter = adapter
      class_exec(&body)
    end
  end
  failing = ->(&handler) { made.call { define_method(:perform) { raise trouble }; class_exec(&handler) if handler } }

  endings = {
    "gives a value" => made.call { def perform = :value },
    "gives nil" => made.call { def perform = nil },
    "halted" => made.call { before_perform { throw :abort }; def perform = :value },
    "error with no handler" => failing.call,
    "error for rescue_from" => failing.call { rescue_from(trouble) { :handled } },
    "error for discard_on" => failing.call { discard_on trouble },
    "error for retry_on" => failing.call { retry_on trouble, wait: 1 }
  }
  names = {
    "nothing" => made.call {}, "a symbol" => made.call { queue_as :mail }, "a string" => made.call { queue_as "mail" },
    "a block that gives a name" => made.call { queue_as { :mail } }, "a block that gives nil" => made.call { queue_as { nil } }
  }

  results = check.observing do
    check.holds("perform_now on a job gives what the call on its class gives, and hands perform the arguments") do
      twice = made.call { def perform(number) = number * 2 }
      [twice.perform_now(4), twice.new(4).perform_now] == [8, 8]
    end
    check.holds("retry_on sends the job to its queue again, and discard_on does not") do
      adapter.kept.clear
      endings.fetch("error for discard_on").perform_now
      dropped = adapter.kept.size
      endings.fetch("error for retry_on").perform_now
      [dropped, adapter.kept.size] == [0, 1]
    end
    check.holds("the block of queue_as sees the arguments, runs once for a job, and runs at the first read of the name") do
      runs = 0
      model = made.call { queue_as { runs += 1; arguments.first } }
      job = model.new("mail")
      before = runs
      [before, job.queue_name, job.queue_name, runs] == [0, "mail", "mail", 1]
    end
    check.holds("where a handler takes the cause of an error alone, the call gives the cause") do
      outer = Class.new(StandardError)
      wrapped = ->(&handler) { made.call { define_method(:perform) { begin; raise trouble; rescue trouble; raise outer; end }; class_exec(&handler) } }
      [wrapped.call { rescue_from(trouble) { :handled } }, wrapped.call { discard_on trouble }, wrapped.call { retry_on trouble, wait: 1 }].all? { _1.perform_now.instance_of?(trouble) }
    end
    check.holds("a prefix that is set behind queue_as is in the name that a block gives, and not in one that was given") do
      late = [made.call { queue_as :mail }, made.call { queue_as { :mail } }].each { _1.queue_name_prefix = "app" }
      late.map { _1.new.queue_name } == %w[mail app_mail]
    end
    check.holds("an error raises through where its handler raises again, and at the last attempt of retry_on") do
      again = Class.new(StandardError)
      { failing.call { rescue_from(trouble) { raise again } } => again, failing.call { retry_on trouble, attempts: 1 } => trouble }.all? do |job, error|
        job.perform_now
        false
      rescue error
        true
      end
    end
    performed = endings.transform_values do |job|
      case value = job.perform_now
      when :value then "value"
      when trouble then "error"
      else value.inspect
      end
    rescue trouble
      "raised"
    end
    queue = names.to_h do |given, job|
      plain = job.new.queue_name
      # The prefix stands on the class above, as on an ApplicationJob.
      prefixed = Class.new(Class.new(ActiveJob::Base) { self.queue_name_prefix = "app" })
      prefixed.queue_as(:mail) if ["a symbol", "a string"].include?(given)
      prefixed.queue_as { :mail } if given == "a block that gives a name"
      prefixed.queue_as { nil } if given == "a block that gives nil"
      [given, [plain, prefixed.new.queue_name]]
    end
    seen = nil
    job = made.call { queue_as { seen = self; :mail } }.new
    job.queue_name
    { "perform_now" => performed, "queue" => queue, "self" => seen.equal?(job) ? "job" : seen.class.name }
  end
  check.saw(results:)
end
