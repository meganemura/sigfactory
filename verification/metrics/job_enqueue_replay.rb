# frozen_string_literal: true

require "active_support/all"
require "active_record"
require "active_job"
require "active_job/enqueue_after_transaction_commit"
require_relative "../lean/selector_replay"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveJob::Base.include(ActiveJob::EnqueueAfterTransactionCommit) unless ActiveJob::Base < ActiveJob::EnqueueAfterTransactionCommit
ActiveJob::Base.logger = Logger.new(File::NULL)

ActiveRecord::Base.connection.create_table(:enqueue_rows) { |t| t.integer :payload }
class EnqueueRow < ActiveRecord::Base
  validates :payload, numericality: {greater_than: 0}
end

class ReplayJob < ActiveJob::Base
  self.queue_adapter = :test
  def perform = raise("unexpected worker")
end

lines = ["import RestReceiver", "open Sigfactory.RestReceiver"]
[false, true].repeated_permutation(5) do |defer, separate, inner, outer, valid|
  EnqueueRow.delete_all
  ReplayJob.enqueue_after_transaction_commit = defer
  queue = ReplayJob.queue_adapter.enqueued_jobs
  queue.clear
  counts = []
  ActiveRecord::Base.transaction do
    ActiveRecord::Base.connection.execute("SELECT 1")
    ActiveRecord::Base.transaction(requires_new: separate) do
      ActiveRecord::Base.connection.execute("SELECT 1")
      row = EnqueueRow.new(id: 1, payload: valid ? 1 : 0)
      raise unless row.save == valid
      job = ReplayJob.perform_later
      raise unless job && job.successfully_enqueued?
      counts << queue.size
      raise ActiveRecord::Rollback unless inner
    end
    counts << queue.size
    raise ActiveRecord::Rollback unless outer
  end
  counts << queue.size
  value = EnqueueRow.find_by(id: 1)&.payload
  loaded = value.nil? ? "none" : "some [#{Integer(value)}]"
  state = "⟨none, none, some #{valid ? 1 : 0}⟩"
  committed = "(committedScopes #{separate} #{inner} #{outer})"
  lines << "#guard reload (worker #{state} 1 #{valid} #{committed} true) 1 == #{loaded}"
  lines << "#guard enqueueTrace #{defer} #{separate} #{inner} #{outer} == #{counts}"
end
SelectorReplay.verify(lines)
puts "#{(lines.size - 2) / 2} paired enqueue and row traces"
