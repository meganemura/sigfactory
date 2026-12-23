# frozen_string_literal: true

# The contract of what a PermitScrubber gives: `scrub` one of the two
# objects that tell Loofah to go on or to stop, and `scrub_attribute?` true
# or false. README.md beside this file says what it stands on, and why the
# other methods stay untyped.
#
# Boundary: this file writes no signature of its own: the gem ships the
# types. It loads no gem; scrub_results_conformance.rb loads the sanitizer.

require_relative "../../../contract"

module Contracts
  class ScrubResults < Contract
    about "PermitScrubber#scrub gives one of Loofah's two marks, each a plain Object, and scrub_attribute? true or false."

    stands_on "loofah", { "lib/loofah/scrubber.rb" => [] } do |source|
      {} if %w[CONTINUE STOP].all? { source.match?(/^\s*#{_1} = Object\.new\.freeze$/) }
    end
    derives "that both marks are plain Objects, read from the locked Loofah::Scrubber"
    stands_on "rails-html-sanitizer", "lib/rails/html/scrubbers.rb" => [
      "Rails::HTML::PermitScrubber#scrub: return CONTINUE if skip_node?(node)",
      "Rails::HTML::PermitScrubber#scrub: return STOP unless scrub_node(node) == CONTINUE",
      "Rails::HTML::PermitScrubber#scrub_attribute?: !@attributes.include?(name)"
    ]
    at_run_time "Loofah::Scrubber::CONTINUE and STOP", assumed: "no code replaces the two marks that Loofah compares a result with"
    at_run_time "@attributes", free: "Ruby's own `!` gives true or false for what any include? gives, and the gem takes the type away where a file of the app defines another"
    observed_by "scrub_results_conformance"

    SCRUB = "(untyped node) -> ::Object"
    ASKS = "(untyped name) -> bool"
    gives "Rails::HTML::PermitScrubber#scrub", SCRUB, by: ["Rails::HTML::PermitScrubber#scrub"]
    gives "Rails::HTML::PermitScrubber#scrub_attribute?", ASKS, by: ["Rails::HTML::PermitScrubber#scrub_attribute?"], core: ["BasicObject#!"]

    # What scrub gave for a text, a kept element, a dropped one, and a
    # dropped one whose scrub_node says go on; and scrub_attribute? for a
    # name that is on the list, one that is not, and a list whose include?
    # gives nil.
    SEEN = { "marks" => %w[go go stop go], "class" => "Object", "asked" => %w[FalseClass TrueClass TrueClass] }.freeze

    def self.write(page)
      page.observed(**SEEN.transform_keys(&:to_sym))
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      lean.decide "agrees", lean.list(seen.fetch("marks").map { lean.string(_1) }), lean.string(seen.fetch("class")),
        lean.list(seen.fetch("asked").map { lean.string(_1) }),
        about: "Each node gave the mark that the model gives it, and each question true or false."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "", rbs: "class Sieve\n  def scrub: #{SCRUB}\n  def scrub_attribute?: #{ASKS}\nend\n")
      probe.accepts "sieve.scrub_attribute?(\"href\")", sieve: "::Sieve", as: "bool"
      probe.accepts "sieve.scrub(nil).frozen?", sieve: "::Sieve", as: "bool"
      probe.refuses "sieve.scrub_attribute?(\"href\")", sieve: "::Sieve", as: "::String"
      probe.refuses "sieve.scrub(nil)", sieve: "::Sieve", as: "::String"
    end
  end
end
