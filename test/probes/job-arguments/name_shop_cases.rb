# Each way here reaches a job by a name, by data, or on a receiver of no known
# type, so it may run any job, and no job of the file keeps a type that
# leaves out the String. class_shop_cases.rb has the ways that reach one job
# alone, with the control that keeps its type.
# [name, nil, run-time value, target]
WAYS = {
  "Method" => "MethodJob.method(:perform_later).call(\"wide\")",
  "Data" => "job = DataJob.new; job.deserialize(DataJob.new(1).serialize.merge(\"arguments\" => [\"wide\"])); job.perform_now",
  "Built" => "BuiltJob.deserialize(BuiltJob.new(1).serialize.merge(\"arguments\" => [\"wide\"])).perform_now",
  "Executed" => "ExecutedJob.execute(ExecutedJob.new(1).serialize.merge(\"arguments\" => [\"wide\"]))",
  "Base" => "ActiveJob::Base.execute(BaseJob.new(1).serialize.merge(\"arguments\" => [\"wide\"]))",
  "Variable" => "job = VariableJob.new(1); job.instance_variable_set(:@arguments, [\"wide\"]); job.enqueue",
  "Writer" => "job = WriterJob.new(1); job.send(:arguments=, [\"wide\"]); job.enqueue",
  "Computed" => "job = ComputedJob; job.public_send(name, \"wide\")",
  "Bound" => "BoundJob.instance_method(:perform).bind_call(BoundJob.new, \"wide\")",
  "Configured" => "job = ConfiguredJob.set(wait: 1); job.perform_later(\"wide\")",
  "Included" => "IncludedJob.perform_later(1)",
  "Paged" => "PagedJob.perform_later(1)",
  "Given" => "GivenJob.give([]).each { |job| job.perform_later(\"wide\") }",
  "Mixed" => "Object.new.extend(MixedSender).send_wide"
}.freeze
BODIES = {
  "Included" => "include WideBefore",
  "Given" => "def self.give(jobs) = jobs << self"
}.freeze
SHOP = {
  "write" => {
    **WAYS.keys.to_h { |name| ["app/jobs/#{name.downcase}_job.rb", "class #{name}Job < ActiveJob::Base\n  #{BODIES[name]}\n  def perform(size) = nil\nend\n"] },
    "app/models/concerns/mixed_sender.rb" => "module MixedSender\n  def send_wide = MixedJob.perform_now(self)\nend\n",
    "app/jobs/concerns/wide_before.rb" => "module WideBefore\n  extend ActiveSupport::Concern\n  included { before_perform :widen }\n  def widen = arguments.map!(&:to_s)\nend\n",
    "app/views/orders/_wide.html.erb" => "<% PagedJob.perform_later(\"wide\") %>\n",
    "app/models/mixed_box.rb" => "class MixedBox\n  include MixedSender\nend\n",
    "app/models/parcel_sender.rb" => <<~RUBY
      class ParcelSender
        def send_all
          #{(WAYS.keys - %w[Mixed]).map { "#{_1}Job.perform_later(1)" }.join("\n    ")}
        end

        def send_wide(name)
          #{WAYS.values.join("\n    ")}
        end
      end
    RUBY
  }
}.freeze
CASES = [
  *(WAYS.keys - %w[Mixed]).map { |name| ["JN #{name}", nil, '"wide"', "#{name}Job#perform(size)"] },
  ["JN Mixed", nil, "Instance[%w[Object BasicObject]]", "MixedJob#perform(size)"]
].freeze
