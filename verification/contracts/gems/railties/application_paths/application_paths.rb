# frozen_string_literal: true

# The contract of Rails.root and Rails.public_path: the root of the booted
# application's configuration and the folder of its public files, each a
# Pathname. README.md beside this file says what it stands on.
#
# Boundary: this file writes no signature of its own: the gem ships the
# types. It loads no gem; application_paths_conformance.rb loads Railties.

require_relative "../../../contract"

module Contracts
  class ApplicationPaths < Contract
    about "Rails.root gives the Pathname that the application's configuration holds, and Rails.public_path a new Pathname."
    after "configure_block"

    stands_on "railties",
      "lib/rails.rb" => [
        "Rails::<<self#root: application && application.config.root",
        "Rails::<<self#public_path: application && Pathname.new(application.paths[\"public\"].first)",
        "Rails::<<self#application: @application ||= (app_class.instance if app_class)"
      ],
      "lib/rails/application.rb" => [
        "Rails::Application#config: @config ||= Application::Configuration.new(self.class.find_root(self.class.called_from))",
        "Rails::Application::<<self#find_root: find_root_with_flag \"config.ru\", from, Dir.pwd"
      ],
      "lib/rails/engine.rb" => [
        "Rails::Engine.find_root_with_flag: raise \"Could not find root path for \#{self}\" unless root",
        "Rails::Engine.find_root_with_flag: Pathname.new File.realpath root",
        "Rails::Engine::<<self#find_root: find_root_with_flag \"lib\", from"
      ],
      "lib/rails/engine/configuration.rb" => [
        "Rails::Engine::Configuration#initialize: @root = root",
        "Rails::Engine::Configuration#root=: @root = paths.path = Pathname.new(value).expand_path"
      ]
    at_run_time "Rails.application", guarded: "the gem types both where the booted app holds an instance of its own class of Rails::Application, and takes both types away where a file of the app calls application="
    at_run_time "@root", assumed: "only Rails makes a configuration, with the folder that find_root found"
    observed_by "application_paths_conformance"

    PATHNAME = "() -> ::Pathname"
    FOUND = ["Rails::Engine::<<self#find_root", "Rails::Application::<<self#find_root", "Rails::Engine.find_root_with_flag"].freeze
    CONFIGURED = ["Rails::Engine::Configuration#initialize", "Rails::Engine::Configuration#root="].freeze
    # A configuration that code makes by itself holds the root it was
    # given, or nil, so the gem takes this type away where a file of the app
    # names the class (Workspace::SPELLED).
    gives "Rails::Engine::Configuration#root", PATHNAME, by: [*CONFIGURED, *FOUND], reads: "@root", writers: ["root="]
    gives "Rails::<<self#root", PATHNAME, expands: "rails_root", through: "Rails::Engine::Configuration#root",
      by: ["Rails::<<self#root", "Rails::<<self#application", "Rails::Application#config", *CONFIGURED, *FOUND]
    gives "Rails::<<self#public_path", PATHNAME, expands: "rails_application", makes: "Pathname",
      by: ["Rails::<<self#public_path", "Rails::<<self#application"]

    # What the conformance must see: the class each reader gives, for the
    # root that Rails found and after a write of each kind of value, and
    # that a configuration made by hand holds what it was given.
    SEEN = { "found" => "Pathname", "written" => %w[Pathname Pathname], "refused" => true, "public" => %w[Pathname Pathname], "by_hand" => "NilClass" }.freeze

    def self.write(page)
      page.observed(**SEEN.transform_keys(&:to_sym))
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      lean.decide "agrees", lean.list([seen.fetch("found"), *seen.fetch("written"), *seen.fetch("public")].map { lean.string(_1) }),
        (seen.fetch("refused") == true).to_s, lean.string(seen.fetch("by_hand")),
        about: "Each read gave a Pathname, a write of nil raised, and a configuration made by hand held nil."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "", rbs: "class Desk\n  def root: () -> ::Pathname\nend\n")
      probe.accepts "desk.root.join(\"config\").to_s", desk: "::Desk", as: "::String"
      probe.refuses "desk.root.join(\"config\")", desk: "::Desk", as: "::String"
    end
  end
end
