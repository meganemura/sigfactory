# frozen_string_literal: true

# Lean holds what the conformance saw to the model of the application_routes
# contract. Each change below breaks one row, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "application_routes"

class ApplicationRoutesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => Contracts::ApplicationRoutes::SEEN.merge(changed.transform_keys(&:to_s)) }
  end

  def test_lean_holds_the_rows_to_the_model_and_each_change_is_refused
    assert_certificate(
      "a path that is no String" => { path: "Integer" },
      "a direct helper that gives another class" => { direct: %w[String Symbol] },
      "a module made again for a second read" => { same_module: false },
      "a route set made again" => { same_set: false },
      "a path helper where none was asked for" => { without_paths: true }
    ) { |**changed| certified("application_routes", report: report(**changed), signatures: "") }
  end
end
