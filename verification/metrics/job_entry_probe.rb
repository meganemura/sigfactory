# frozen_string_literal: true

require "active_support/all"
require "active_job"

ActiveJob::Base.logger = nil
class EntryBaseJob < ActiveJob::Base
  self.queue_adapter = :inline
  SEEN = []
  def perform(*args)
    SEEN << [method(:perform).owner, args.map(&:class)]
  end
end

class EntryInheritedJob < EntryBaseJob
end

class EntryOverrideJob < EntryBaseJob
  def perform(*args)
    SEEN << [method(:perform).owner, args.map(&:class)]
  end
end

payload = JSON.parse(JSON.generate(EntryBaseJob.new(false).serialize))
EntryBaseJob.perform_later("queued")
EntryInheritedJob.perform_now(1)
EntryBaseJob.new.perform(nil)
EntryOverrideJob.perform_now(0.5)
ActiveJob::Base.execute(payload)
expected = [[EntryBaseJob, [String]], [EntryBaseJob, [Integer]], [EntryBaseJob, [NilClass]],
            [EntryOverrideJob, [Float]], [EntryBaseJob, [FalseClass]]]
raise "route mismatch" unless EntryBaseJob::SEEN == expected
puts "5 routes, 4 entries to base implementation"
