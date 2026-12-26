# frozen_string_literal: true

# The contract of Rails.env: an ActiveSupport::EnvironmentInquirer, whose
# questions about the default environments give true or false. README.md
# beside this file says what it stands on.
#
# Boundary: this file writes no signature of its own: the gem ships the
# types. It loads no gem; environment_reader_conformance.rb loads Railties.

require_relative "../../../contract"

module Contracts
  class EnvironmentReader < Contract
    about "Rails.env gives an ActiveSupport::EnvironmentInquirer, whose development?, test?, production?, and local? give a bool."
    after "configure_block"

    INQUIRER = "ActiveSupport::EnvironmentInquirer"
    MISSING = "ActiveSupport::StringInquirer#method_missing"
    LOOP = <<~'STATEMENT'.chomp.gsub(/^(?=.)/, "    ").lstrip.freeze
      DEFAULT_ENVIRONMENTS.each do |env|
        class_eval <<~RUBY, __FILE__, __LINE__ + 1
          def #{env}?
            @#{env}
          end
        RUBY
      end
    STATEMENT

    stands_on "railties", "lib/rails.rb" => [
      "Rails::<<self#env: @_env ||= ActiveSupport::EnvironmentInquirer.new(ENV[\"RAILS_ENV\"].presence || ENV[\"RACK_ENV\"].presence || \"development\")",
      "Rails::<<self#env=: @_env = ActiveSupport::EnvironmentInquirer.new(environment)"
    ]
    stands_on "activesupport",
      "lib/active_support/environment_inquirer.rb" => [
        "ActiveSupport::EnvironmentInquirer#initialize: instance_variable_set :\"@\#{default}\", env == default",
        "ActiveSupport::EnvironmentInquirer#initialize: @local = in? LOCAL_ENVIRONMENTS",
        "ActiveSupport::EnvironmentInquirer#local?: @local"
      ],
      "lib/active_support/string_inquirer.rb" => ["ActiveSupport::StringInquirer#method_missing: self == method_name[0..-2]"],
      "lib/active_support/core_ext/object/inclusion.rb" => ["Object#in?: another_object.include?(self)"]
    at_run_time "@_env", guarded: "both methods that write it make an #{INQUIRER}, and a write of the app takes the type away"
    at_run_time "the class of the environment the app booted with", guarded: "the gem types Rails.env where that object has no method of its own and no module stands between its classes and String"
    at_run_time "== of a String and include? of an Array", guarded: "the booted app says that Ruby answers each (core:), and the texts of the app are read on each run"
    observed_by "environment_reader_conformance"

    gives "Rails::<<self#env", "() -> ::#{INQUIRER}", by: ["Rails::<<self#env", "Rails::<<self#env="],
      keeps: "@_env", makes: INQUIRER, expands: "rails_environment"
    # The questions that one loop of the library defines.
    %w[development test production].each do |name|
      gives "#{INQUIRER}##{name}?", "() -> bool", by: ["#{INQUIRER}#initialize"], defined_by: LOOP, shape: "()", variables: ["@#{name}"], core: ["String#=="], closed: true, library_value: true
    end
    gives "#{INQUIRER}#local?", "() -> bool", by: ["#{INQUIRER}#local?", "#{INQUIRER}#initialize", "Object#in?"], keeps: "@local",
      core: ["Array#include?", "String#==", "String#in?"], closed: true
    # A question about any other environment, which method_missing answers.
    answers "#{INQUIRER}#%{accessor}", "(*untyped, **untyped) ?{ (untyped) -> untyped } -> untyped", by: [MISSING], answered_by: MISSING, expands: "environment_questions"

    # What the conformance must see: the class of the environment at first
    # and after a write, what each question gives, and what a question about
    # an environment of the app's own gives.
    SEEN = { "classes" => [INQUIRER, INQUIRER], "asked" => [true, false, false, true], "written" => [false, false, false, false], "own" => [true, false] }.freeze

    def self.write(page)
      page.observed(**SEEN.transform_keys(&:to_sym))
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      row = ->(name) { lean.list(seen.fetch(name).map(&:to_s)) }
      lean.decide "agrees", lean.list(seen.fetch("classes").map { lean.string(_1) }), row.("asked"), row.("written"), row.("own"),
        about: "Rails.env was an EnvironmentInquirer before and after a write, and each question gave true for the environment it names alone."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "", rbs: "class Desk\n  def env: () -> ::#{INQUIRER}\nend\nmodule ActiveSupport\n  class StringInquirer < ::String\n  end\n" \
        "  class EnvironmentInquirer < ::ActiveSupport::StringInquirer\n    def test?: () -> bool\n  end\nend\n")
      probe.accepts "desk.env.test?", desk: "::Desk", as: "bool"
      probe.refuses "desk.env.test?", desk: "::Desk", as: "::String"
    end
  end
end
