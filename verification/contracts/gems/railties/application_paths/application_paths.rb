# frozen_string_literal: true

require_relative "../../../contract"

module Contracts
  class ApplicationPaths < Contract
    about "The root and public directory of a booted Rails application are Pathnames."
    after "application_surface"
    stands_on "railties",
      "lib/rails.rb" => ["@application ||= (app_class.instance if app_class)", "application && application.config.root",
                         'application && Pathname.new(application.paths["public"].first)'],
      "lib/rails/application.rb" => ["def config # :nodoc:", 'find_root_with_flag "config.ru", from, Dir.pwd'],
      "lib/rails/engine.rb" => ["Pathname.new File.realpath root"],
      "lib/rails/engine/configuration.rb" => ["Rails::Engine::Configuration#initialize: @root = root",
                                             "@root = paths.path = Pathname.new(value).expand_path"]
    at_run_time "Rails.application and the configuration root", assumed: "Rails has booted and keeps the same application and standard configuration. Only the stock root writer changes the root."
    assumes "Rails has booted with its standard application configuration and Pathname implementation."
    observed_by "application_paths_conformance", on: :archives

    # The application and config contracts own the application= and config=
    # guards. Depending on those members withdraws the paths with them.
    gives "Rails::<<self#root", "() -> ::Pathname", expands: "rails_root", closed: true,
      by: ["Rails::<<self#root", "Rails::<<self#application", "Rails::Application#config",
           "Rails::Application::<<self#find_root", "Rails::Engine.find_root_with_flag",
           "Rails::Engine::Configuration#initialize", "Rails::Engine::Configuration#root="]
    gives "Rails::<<self#public_path", "() -> ::Pathname", expands: "rails_application",
      by: ["Rails::<<self#public_path", "Rails::<<self#application"]

    def self.write(page)
      page.observed(root: true, public_path: true, normalized: true)
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      lean.decide "agrees", *%w[root public_path normalized].map { (seen.fetch(_1) == true).to_s },
        about: "The application paths and the root after assignment are Pathnames."
    end
  end
end
