# frozen_string_literal: true

require_relative "../../../contract"

module Contracts
  class ApplicationCache < Contract
    about "Rails.cache reads a booted store when the application preserves it."
    after "application_surface"
    stands_on "railties", "lib/rails.rb" => [
      "@application ||= (app_class.instance if app_class)",
      "attr_accessor :app_class, :cache, :logger"
    ]
    at_run_time "Rails.cache", assumed: "The application keeps the Store observed after boot. No unchecked code replaces it."
    assumes "No unchecked cache= calls or reflective writes after boot."
    observed_by "application_cache_conformance", on: :archives

    gives "Rails::<<self#cache", "() -> ::ActiveSupport::Cache::Store", reads: "@cache",
      by: ["Rails::<<self#application"], writers: ["cache="], expands: "rails_cache", closed: true

    def self.write(page)
      page.observed(store: true, replacement: true, absent: true)
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      lean.decide "agrees", *%w[store replacement absent].map { (seen.fetch(_1) == true).to_s },
        about: "The accessor preserves a store, an arbitrary replacement and nil."
    end
  end
end
