# A test hands each job `Customer.first`, which may be nil. The parameter may
# take the class alone only where no code reads that nil: each job here but
# the controls shows it to a line of its own, so its type must hold nil, or
# the parameter stays untyped. The controls end in a NoMethodError for nil.
# The Steepfile names no test, since a caller in a file that a check reports on
# keeps its nil: TellerJob has such a caller in app/. A caller there that tests
# the variable itself is asked about like one in a test, and here the call
# between the test and the use takes the value away (Seller).
# [name, nil, run-time value, target]
BODIES = {
  "Kept" => "def perform(customer)\n    @kept = customer\n    customer.email\n  end",
  "Asked" => "def perform(customer) = customer ? customer.email : \"none\"",
  "Logged" => "def perform(customer)\n    Rails.logger.info(customer)\n    customer.email\n  end",
  "Tried" => "def perform(customer) = customer.try(:email)",
  "Rescued" => "def perform(customer)\n    customer.email\n  rescue NoMethodError\n    Rails.logger.info(customer)\n  end",
  "Late" => "def perform(customer, late: false)\n    customer.email if late\n    Rails.logger.info(customer)\n  end",
  "Own" => "def perform(customer) = skip?(customer)\n\n  def skip?(customer) = customer.nil?",
  "Two" => "def perform(customer) = one(customer)\n\n  def one(customer) = two(customer)\n\n  def two(person) = [person].compact.size",
  "Rest" => "def perform(customer) = skip?(customer)\n\n  def skip?(*customers) = customers.compact.size",
  "Above" => "def perform(customer) = skip?(customer)\n\n  def skip?(customer) = customer.email.nil?",
  "Mixed" => "prepend SkipsNone\n\n  def perform(customer) = skip?(customer)\n\n  def skip?(customer) = customer.email.nil?",
  "Stubbed" => "def perform(customer) = skip?(customer)\n\n  def skip?(customer) = customer.email.nil?",
  "Renamed" => "def perform(customer) = skip?(customer)\n\n  def gone?(customer) = customer.nil?\n  alias skip? gone?",
  "Made" => "def perform(customer) = skip?(customer)\n\n  define_method(:skip?) { |customer| customer.nil? }",
  "Block" => "def perform(customer)\n    [1].each { customer.email if _1 > 1 }\n    Rails.logger.info(customer)\n  end",
  "Default" => "def perform(customer, kept = customer) = customer.email",
  "Patched" => "def perform(customer)\n    customer.zmail\n    Rails.logger.info(customer)\n  end",
  "Super" => "def perform(customer)\n    super\n    customer.email\n  end"
}.freeze
CONTROLS = {
  "Plain" => "def perform(customer) = customer.email",
  "Behind" => "def perform(customer)\n    return if !@late && held?(customer)\n\n    mail = customer.email\n    Rails.logger.info([customer, mail])\n  end\n\n  private\n\n  def held?(customer) = customer.email.nil?",
  "Elsewhere" => "def perform(customer) = closed_for?(customer)\n\n  def closed_for?(customer) = customer.email.nil?"
}.freeze
TESTED = BODIES.merge(CONTROLS).except("Stubbed", "Above").transform_keys { "Tested#{_1}" }.freeze
JOBS = BODIES.merge(CONTROLS).freeze
SHOP = {
  "write" => {
    "Steepfile" => "target :app do\n  signature \"sig\"\n  check \"app\"\nend\n",
    "app/jobs/teller_job.rb" => "class TellerJob < ActiveJob::Base\n  def perform(customer) = customer.email\nend\n",
    "app/models/teller.rb" => <<~RUBY,
      class Teller
        def initialize = @customer = Customer.first

        def tell
          return 0 unless ready?

          TellerJob.new.perform(@customer)
        end

        def ready? = !@customer.nil?
      end
    RUBY
    "app/models/seller.rb" => <<~RUBY,
      class Seller
        def initialize = @customer = Customer.first

        #{TESTED.keys.map { "def #{_1.downcase} = @customer && drop && #{_1}Job.new.perform(@customer)" }.join("\n\n  ")}

        private

        def drop
          @customer = nil
          true
        end
      end
    RUBY
    **JOBS.merge(TESTED).to_h { |name, body| ["app/jobs/#{name.sub(/(?<=Tested)/, "_").downcase}_job.rb", "class #{name}Job < #{name.end_with?("Super") ? "BaseJob" : "ActiveJob::Base"}\n  #{body}\nend\n"] },
    "app/jobs/base_job.rb" => "class BaseJob < ActiveJob::Base\n  def perform(customer) = Rails.logger.info(customer)\nend\n",
    "app/jobs/lower_job.rb" => "class LowerJob < AboveJob\n  def skip?(customer) = customer.nil?\nend\n",
    "app/jobs/concerns/skips_none.rb" => "module SkipsNone\n  def skip?(customer) = customer.nil?\nend\n",
    "app/models/shelf.rb" => "class Shelf\n  def closed_for?(book) = book.nil?\nend\n",
    "config/initializers/zmail.rb" => "class NilClass\n  def zmail = \"none\"\nend\n",
    "test/jobs/nil_jobs_test.rb" => <<~RUBY
      require "test_helper"

      class NilJobsTest < ActiveSupport::TestCase
        def setup
          @customer = Customer.first
        end

        #{JOBS.keys.map { "test(\"#{_1}\") { #{_1}Job.new.perform(@customer) }" }.join("\n  ")}

        test "a job with a method of its own" do
          job = StubbedJob.new
          def job.skip?(customer) = customer.nil?
          job.perform(@customer)
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["a caller that a check reports on", nil, "nil", "TellerJob#perform(customer)"],
  *BODIES.keys.map { |name| ["#{name}Job shows the nil", nil, "nil", "#{name}Job#perform(customer)"] },
  *TESTED.keys.reject { CONTROLS.key?(_1.delete_prefix("Tested")) }.map { |name| ["#{name}Job shows the nil", nil, "nil", "#{name}Job#perform(customer)"] },
  *TESTED.keys.select { CONTROLS.key?(_1.delete_prefix("Tested")) }.map { |name| ["#{name}Job control", nil, "Instance[%w[Customer]]", "#{name}Job#perform(customer)"] },
  *CONTROLS.keys.map { |name| ["#{name}Job control", nil, "Instance[%w[Customer]]", "#{name}Job#perform(customer)"] }
].freeze
