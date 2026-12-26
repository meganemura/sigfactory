# frozen_string_literal: true

# What the contract gives the gem: deliver_later and deliver_later! give
# the job or false, each closed over the methods on its way to the queue;
# it puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "later_deliveries"

class LaterDeliveriesTest < Minitest::Test
  include Contracts::ContractCase

  GIVES = Contracts::LaterDeliveries.gives.to_h { [_1.fetch(:method), _1] }.freeze

  def test_the_gem_gets_the_job_or_false
    type = "(?untyped options) -> (::ActiveJob::Base | false)"
    assert_equal({ "ActionMailer::MessageDelivery#deliver_later" => type, "ActionMailer::MessageDelivery#deliver_later!" => type }, GIVES.transform_values { _1.fetch(:type) })
  end

  # A delivery or a job class with a def of its own can give any value.
  def test_each_call_is_closed_over_its_way_to_the_queue
    GIVES.each_value do |given|
      assert given.fetch(:closed)
      assert_equal "mail_delivery_jobs", given.fetch(:expands)
      %w[ActionMailer::MessageDelivery#enqueue_delivery ActiveJob::ConfiguredJob#perform_later ActiveJob::Enqueuing#enqueue].each { assert_includes given.fetch(:calls), _1 }
    end
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("later_deliveries", text: "class ::Parcel\nend\n", sources: {}, seen: { endings: Contracts::LaterDeliveries::ENDINGS })
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
