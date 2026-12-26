# frozen_string_literal: true

# Lean holds who answered each name in the conformance to its model of a
# call on a zoned time, and refuses a run that saw another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "forwarded_time_methods"

class ForwardedTimeMethodsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  SEEN = Contracts::ForwardedTimeMethods::SEEN

  def certify(rows: {}, declared: {})
    seen = { "rows" => SEEN.fetch(:rows).merge(rows), "declared" => SEEN.fetch(:declared).merge(declared) }
    certified("forwarded_time_methods", report: { "observations" => seen }, signatures: "")
  end

  def test_lean_holds_each_answer_to_the_model
    assert_certificate(
      "a name of Time that raises" => { rows: { "monday?" => [false, "public", "none"] } },
      "a name of the class that went to the Time" => { rows: { "hour" => [true, "public", "time"] } },
      "a private name of Time that raises" => { rows: { "first_hour" => [false, "private", "none"] } },
      "a name neither has that was answered" => { rows: { "no_such_thing" => [false, "absent", "time"] } },
      "a declared name that was not sent" => { declared: { "sent" => false } },
      "a name of Time that no one declares" => { declared: { "complete" => false } }
    ) { |**change| certify(**change) }
  end
end
