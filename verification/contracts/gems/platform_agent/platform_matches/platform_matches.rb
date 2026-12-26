# frozen_string_literal: true

# The contract of PlatformAgent's match?: a class of the app that
# inherits from PlatformAgent asks it whether the user agent matches a
# pattern, and it gives true or false. README.md beside this file says
# what it stands on.
#
# Boundary: the pipeline writes no signature from it. Only the gem does,
# where the booted app holds the reviewed body.

require_relative "../../../contract"

module Contracts
  class PlatformMatches < Contract
    about "PlatformAgent#match? says true or false of a pattern, with no user agent too."

    stands_on "platform_agent", "lib/platform_agent.rb" => [
      "PlatformAgent#match?: user_agent_string.to_s.match?(pattern)"
    ]
    at_run_time "the user agent the platform was made with", free: "to_s gives a String of every value, nil included, and String#match? gives true or false of any pattern it takes"
    observed_by "platform_matches_conformance", on: :archives
    assumes "the user agent's to_s gives a String, as Ruby's own does"

    TYPE = "(untyped pattern) -> bool"
    gives "PlatformAgent#match?", TYPE, by: ["PlatformAgent#match?"]

    # What the conformance must see for each user agent, with a pattern
    # that matches a phone.
    SEEN = { "phone" => "true", "desktop" => "false", "none" => "false" }.freeze

    def self.write(page)
      page.observed(matches: SEEN)
    end

    # Lean decides what the conformance saw against the model.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("matches")
      lean.decide "agrees", *%w[phone desktop none].map { ANSWERS.fetch(seen[_1], "none") }, about: "A phone matched, and a desktop and no user agent did not."
    end

    ANSWERS = { "true" => "(some true)", "false" => "(some false)" }.freeze
    private_constant :ANSWERS

    def self.examples(probe, _report)
      probe.with(ruby: "class Porthole\nend\n", rbs: "class Porthole\n  def self.match?: #{TYPE}\nend\n")
      probe.accepts "Porthole.match?(/iPhone/)", as: "bool"
      probe.refuses "Porthole.match?(/iPhone/)", as: "::String"
    end
  end
end
