# frozen_string_literal: true

require "active_support/all"
require "active_record"
require "active_job"
require "active_job/enqueue_after_transaction_commit"
require_relative "../lean/selector_replay"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveJob::Base.include(ActiveJob::EnqueueAfterTransactionCommit) unless ActiveJob::Base < ActiveJob::EnqueueAfterTransactionCommit
ActiveJob::Base.logger = Logger.new(File::NULL)

class AdapterFailure < StandardError; end

class ScriptedAdapter
  attr_reader :queued, :attempts

  def initialize(script)
    @script = script
    @queued = @attempts = 0
  end

  def enqueue(_job)
    outcome, accepted = @script.fetch(@attempts)
    @attempts += 1
    @queued += 1 if accepted
    raise ActiveJob::EnqueueError if outcome == :refused
    raise AdapterFailure if outcome == :raised
    accepted
  end

  def enqueue_at(*) = raise("unexpected scheduled job")
end

class FailureJob < ActiveJob::Base
  def perform = raise("unexpected worker")
end

ActiveRecord::Base.connection.create_table(:failure_rows)
class FailureRow < ActiveRecord::Base; end

lines = ["import EnqueueFailure", "open Sigfactory.EnqueueFailure"]
outcomes = %i[ok refused raised].product([false, true])
outcomes.repeated_permutation(2) do |script|
  a, b = script.map { |kind, accepted| "⟨.#{kind}, #{accepted}⟩" }
  [false, true].each do |defer|
    FailureRow.delete_all
    adapter = ScriptedAdapter.new(script)
    FailureJob.queue_adapter = adapter
    FailureJob.enqueue_after_transaction_commit = defer
    returns = []
    raised = false
    begin
      ActiveRecord::Base.transaction do
        FailureRow.create!
        returns << !!FailureJob.perform_later
        returns << !!FailureJob.perform_later unless returns.last
      end
    rescue AdapterFailure
      raised = true
    end
    actual = "⟨#{returns}, #{adapter.attempts}, #{adapter.queued}, #{raised}, #{FailureRow.exists?}⟩"
    model = defer ? "deferred #{a}" : "immediate #{a} #{b}"
    lines << "#guard decide (#{model} = #{actual})"
  end
end
SelectorReplay.verify(lines)
puts "#{lines.size - 2} failure policy comparisons"
