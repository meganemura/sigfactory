# frozen_string_literal: true

# Lean holds what the conformance saw to the model of a job's way: each
# way gave perform the arguments of the call. One that lost the keywords,
# and a way that was not run, are refused.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "job_arguments"

class JobArgumentsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  SEEN = Contracts::JobArguments::SEEN

  def report(ways = SEEN) = { "observations" => { "ways" => ways } }

  def test_lean_holds_each_way_to_the_model_and_a_lost_keyword_is_refused
    lost = SEEN.merge("perform_later" => [*Contracts::JobArguments::GOT.take(4), { "String" => "Symbol" }])
    assert_certificate("a keyword that came back under a String" => [lost], "a way that did not run" => [SEEN.except("new_enqueue")]) do |*ways|
      certified("job_arguments", report: report(*ways), signatures: "")
    end
  end

  def test_no_observation_stops_the_writer
    assert_raises(KeyError) { certified("job_arguments", report: { "observations" => {} }, signatures: "") }
  end
end
