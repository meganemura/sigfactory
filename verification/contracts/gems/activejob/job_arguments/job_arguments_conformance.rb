# frozen_string_literal: true

# Runs a job of its own by each way that names its class, on Active Job's
# test adapter and with each waiting job kept as JSON, and records the
# shape of what perform got. The records are rows of a table of its own in
# memory.
require_relative "../../../conformance"

module JobArgumentsConformance; end

Contracts::Conformance.run("job_arguments", database: :memory, plan: :required) do |check|
  require "active_job"
  require "global_id"
  check.table(:sigfactory_packed_parcels) { |t| t.string :label }
  parcel = JobArgumentsConformance.const_set(:Parcel, Class.new(ActiveRecord::Base) do
    self.table_name = "sigfactory_packed_parcels"
    include GlobalID::Identification
  end)
  GlobalID.app ||= "sigfactory-conformance"
  got = []
  job = JobArgumentsConformance.const_set(:PackJob, Class.new(ActiveJob::Base) do
    define_method(:perform) { |count, record, words, records, note:| got << [count, record, words, records, { note: }] }
  end)
  # A block around perform that writes an argument, as an app puts the record
  # in the place of its id.
  finding = JobArgumentsConformance.const_set(:FindingJob, Class.new(job) do
    around_perform do |running, block|
      id = running.arguments[1]
      running.arguments[1] = id.is_a?(Integer) ? parcel.find(id) : id
      block.call
    end
  end)
  ActiveJob::Base.queue_adapter = :test
  ActiveJob::Base.logger = Logger.new(nil)
  one = parcel.create!(label: "boxed")
  two = parcel.create!(label: "sent")
  shape = lambda do |value|
    case value
    when parcel then "record"
    when Array then ["Array", *value.map(&shape)]
    when Hash then value.to_h { |key, each| [key.is_a?(Symbol) ? key.name : key.class.name, shape.call(each)] }
    else value.class.name
    end
  end
  passed = [3, one, ["boxed", :fragile], [one, two]]
  by_id = [3, one.id, ["boxed", :fragile], [one, two]]
  waits = lambda do |&enqueue|
    jobs = ActiveJob::Base.queue_adapter.enqueued_jobs
    jobs.clear
    enqueue.call
    # A queue keeps the job as JSON, so it is run from what JSON gives back.
    ActiveJob::Base.execute(JSON.parse(JSON.generate(jobs.fetch(0).reject { |key, _| key.is_a?(Symbol) })))
  end
  ways = {
    "perform_now" => -> { job.perform_now(*passed, note: :fragile) },
    "perform_later" => -> { waits.call { job.perform_later(*passed, note: :fragile) } },
    "set_perform_now" => -> { job.set(queue: "packing").perform_now(*passed, note: :fragile) },
    "set_perform_later" => -> { waits.call { job.set(queue: "packing").perform_later(*passed, note: :fragile) } },
    "new_enqueue" => -> { waits.call { job.new(*passed, note: :fragile).enqueue } },
    "written_perform_now" => -> { finding.perform_now(*by_id, note: :fragile) },
    "written_perform_later" => -> { waits.call { finding.perform_later(*by_id, note: :fragile) } }
  }
  seen = ways.to_h do |name, way|
    got.clear
    way.call
    check.holds("perform ran once by #{name}") { got.size == 1 }
    check.holds("the records of #{name} are the rows it was given") { got.fetch(0).values_at(1, 3).flatten.map(&:id) == [one.id, one.id, two.id] }
    [name, got.fetch(0).map(&shape)]
  end
  check.saw(ways: seen)
end
