# A job's perform takes its type from the calls that name the job, and each
# job here gets another value by a way that hands on the class, the job, or
# its arguments. The type must hold that value, or the parameter stays
# untyped. The last cases are the controls that keep a type.
# [name, nil, run-time value, target]
WAYS = {
  "Local" => "job = LocalJob; job.perform_later(\"wide\")",
  "Listed" => "[ListedJob].each { |job| job.perform_later(\"wide\") }",
  "Keyed" => "{ job: KeyedJob }.fetch(:job).perform_later(\"wide\")",
  "Then" => "ThenJob.then { _1.perform_later(\"wide\") }",
  "Tap" => "TapJob.tap { |job| job.perform_now(\"wide\") }",
  "Evaluated" => "EvaluatedJob.class_eval { perform_later(\"wide\") }",
  "Small" => "SmallerJob.perform_later(\"wide\")",
  "Own" => "OwnJob.wide",
  "OwnNew" => "OwnNewJob.wide",
  "Extended" => "ExtendedJob.wide",
  "Assigned" => "job = AssignedJob.new(1); job.arguments = [\"wide\"]; job.enqueue",
  "Replaced" => "job = ReplacedJob.new(1); job.arguments.replace([\"wide\"]); job.enqueue",
  "Pushed" => "PushedJob.new(1).tap { |job| job.arguments[0] = \"wide\" }.enqueue",
  "All" => "ActiveJob.perform_all_later(AllJob.new(\"wide\"))",
  "Direct" => "DirectJob.new.perform(\"wide\")",
  "Constant" => "WIDE_JOB.perform_later(\"wide\")",
  "Aliased" => "AliasedJob.later(\"wide\")",
  "Before" => "BeforeJob.perform_later(1)",
  "Rescued" => "RescuedJob.perform_later(1)",
  "Splat" => "SplatJob.perform_later(*[\"wide\"])",
  "Started" => "StartedJob.perform_later(1)",
  "Kept" => "@job = KeptJob; @job.perform_later(\"wide\")",
  "Returned" => "job_for_wide.perform_later(\"wide\")"
}.freeze
BODIES = {
  "Own" => "def self.wide = perform_later(\"wide\")",
  "OwnNew" => "def self.wide = new(\"wide\").enqueue",
  "Extended" => "extend WideLater",
  "Aliased" => "class << self\n    alias later perform_later\n  end",
  "Before" => "before_perform { self.arguments = [\"wide\"] }",
  "Rescued" => "rescue_from(ArgumentError) { perform(\"wide\") }"
}.freeze
SHOP = {
  "write" => {
    **WAYS.keys.to_h do |name|
      ["app/jobs/#{name.gsub(/(?<=[a-z])(?=[A-Z])/, "_").downcase}_job.rb", <<~RUBY]
        class #{name}Job < ActiveJob::Base
          #{BODIES[name]}
          def perform(size)
            raise ArgumentError if #{name == "Rescued"} && size == 1
          end
        end
      RUBY
    end,
    "app/jobs/smaller_job.rb" => "class SmallerJob < SmallJob\nend\n",
    "app/jobs/plain_job.rb" => "class PlainJob < ActiveJob::Base\n  def perform(size) = nil\nend\n",
    "app/jobs/concerns/wide_later.rb" => "module WideLater\n  def wide = perform_later(\"wide\")\nend\n",
    "config/initializers/wide.rb" => "Rails.application.config.after_initialize { StartedJob.perform_later(\"wide\") if ENV[\"WIDE\"] }\n",
    "app/models/parcel_sender.rb" => <<~RUBY
      class ParcelSender
        WIDE_JOB = ConstantJob

        def job_for_wide = ReturnedJob

        def send_all
          PlainJob.perform_later(1)
          #{WAYS.keys.map { "#{_1}Job.perform_later(1)" }.join("\n    ")}
        end

        def send_wide
          #{WAYS.values.join("\n    ")}
        end
      end
    RUBY
  }
}.freeze
CASES = [
  *WAYS.keys.map { |name| ["JA #{name}", nil, '"wide"', "#{name}Job#perform(size)"] },
  ["JA a call that names the job alone keeps its type", nil, "1", "PlainJob#perform(size)"]
].freeze
