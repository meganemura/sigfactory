# frozen_string_literal: true

require_relative "../../../contract"

module Contracts
  class ApplicationRoutes < Contract
    about "Only the booted Rails application keeps the observed route set."
    after "application_surface"
    stands_on "railties",
      "lib/rails.rb" => ["@application ||= (app_class.instance if app_class)"],
      "lib/rails/engine.rb" => ["def routes(&block)", "@routes ||= config.route_set_class.new_with_config(config)"]
    at_run_time "@routes", assumed: "The application keeps the booted RouteSet. No unchecked code replaces the reader or its slot."
    assumes "The observed application's route set is retained after boot."
    observed_by "application_routes_conformance", on: :archives

    gives "%{application}#routes", "() ?{ (untyped) -> untyped } -> ::ActionDispatch::Routing::RouteSet",
      by: ["Rails::<<self#application", "Rails::Engine#routes"], answered_by: "Rails::Engine",
      keeps: "@routes", expands: "application_routes", closed: true

    def self.write(page)
      page.observed(stock: true, retained: true, other: true)
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      lean.decide "agrees", *%w[stock retained other].map { (seen.fetch(_1) == true).to_s },
        about: "The application's routes were stable while another instance held an unrelated value."
    end
  end
end
