# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "file_fixtures"

class FileFixturesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def test_only_the_file_that_exists_returns_a_path
    assert_certificate("another result" => { found: "other" }, "a missing file returned" => { missing: "pathname" }) do |**changed|
      ends = Contracts::FileFixtures::SEEN.merge(changed.transform_keys(&:to_s))
      certified("file_fixtures", report: { "observations" => { "ends" => ends } }, signatures: "")
    end
  end
end
