# frozen_string_literal: true

require_relative "../../../contract"

module Contracts
  class EnvironmentReader < Contract
    about "Rails.env returns the environment inquirer, including its dynamic predicates."
    after "application_surface"
    stands_on "railties",
      "lib/rails.rb" => [
        'Rails::<<self#env: @_env ||= ActiveSupport::EnvironmentInquirer.new(ENV["RAILS_ENV"].presence || ENV["RACK_ENV"].presence || "development")',
        "Rails::<<self#env=: @_env = ActiveSupport::EnvironmentInquirer.new(environment)"
      ]
    stands_on "activesupport",
      "lib/active_support/string_inquirer.rb" => [
        'ActiveSupport::StringInquirer#method_missing: if method_name.end_with?("?")',
        "ActiveSupport::StringInquirer#method_missing: self == method_name[0..-2]"
      ]
    at_run_time "@_env", assumed: "The stored environment is a standard EnvironmentInquirer. The app does not replace it through unchecked code."
    assumes "The standard predicate dispatch and environment object remain in place after boot."
    observed_by "environment_reader_conformance", on: :archives

    MISSING = "ActiveSupport::StringInquirer#method_missing"
    gives "Rails::<<self#env", "() -> ::ActiveSupport::EnvironmentInquirer",
      by: ["Rails::<<self#env", "Rails::<<self#env=", MISSING],
      keeps: "@_env", writers: ["env="], expands: "rails_environment", closed: true
    answers "ActiveSupport::EnvironmentInquirer#%{accessor}", "(*untyped, **untyped) ?{ (untyped) -> untyped } -> untyped",
      by: [MISSING], answered_by: MISSING, expands: "environment_predicates"

    def self.write(page)
      page.observed(stock: true, custom: true, negative: true)
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      lean.decide "agrees", *%w[stock custom negative].map { (seen.fetch(_1) == true).to_s },
        about: "The environment inquirer answered a custom predicate and rejected a different environment."
    end
  end
end
