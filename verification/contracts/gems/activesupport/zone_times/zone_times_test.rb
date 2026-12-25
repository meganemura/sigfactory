# frozen_string_literal: true

# What the contract gives the gem, and which of it stands behind the app's
# default zone. It puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "zone_times"

class ZoneTimesTest < Minitest::Test
  include Contracts::ContractCase

  def given = Contracts::ZoneTimes.gives.to_h { [_1.fetch(:method), _1] }

  def test_the_types
    zone, time = "::ActiveSupport::TimeZone", "::ActiveSupport::TimeWithZone"
    assert_equal({ "Time::<<self#zone_default" => zone, "Time::<<self#zone" => zone, "Time::<<self#current" => time,
      "ActiveSupport::TimeZone#now" => time, "ActiveSupport::TimeZone#at" => time, "ActiveSupport::TimeZone#local" => time,
      **%w[today tomorrow yesterday].to_h { ["ActiveSupport::TimeZone##{_1}", "::Date"] }, **%w[current tomorrow yesterday].to_h { ["Date::<<self##{_1}", "::Date"] }, "DateTime::<<self#current" => "::DateTime" },
      given.transform_values { _1.fetch(:type).split(" -> ").last })
  end

  # An app may set no zone, and Time.zone is nil there.
  def test_what_reads_the_default_stands_where_the_app_has_one
    gates = given.transform_values { _1[:expands] }
    assert_equal({ "Time::<<self#zone_default" => "default_time_zone", "Time::<<self#zone" => "default_time_zone", "Time::<<self#current" => "current_time",
      "ActiveSupport::TimeZone#now" => nil }, gates.reject { |method, gate| gate.nil? && method != "ActiveSupport::TimeZone#now" })
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("zone_times", text: "class ::Parcel\nend\n", sources: {}, seen: Contracts::ZoneTimes::SEEN)
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
