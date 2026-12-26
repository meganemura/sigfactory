# frozen_string_literal: true

# The contract of a cached fragment's key: `combined_fragment_cache_key`
# gives an Array, whatever the key is. README.md beside this file says what
# it stands on.
#
# Boundary: this file writes no signature of its own: the gem ships the
# type. It loads no gem; fragment_keys_conformance.rb loads Action Pack.

require_relative "../../../contract"

module Contracts
  class FragmentKeys < Contract
    about "The full key of a cached fragment is a new Array."

    KEY = "AbstractController::Caching::Fragments#combined_fragment_cache_key"
    stands_on "actionpack", "lib/abstract_controller/caching/fragments.rb" => [
      "AbstractController::Caching::Fragments#combined_fragment_cache_key: cache_key = [:views, ENV[\"RAILS_CACHE_ID\"] || ENV[\"RAILS_APP_VERSION\"], head, tail]",
      "AbstractController::Caching::Fragments#combined_fragment_cache_key: cache_key.flatten!(1)",
      "AbstractController::Caching::Fragments#combined_fragment_cache_key: cache_key.compact!"
    ]
    at_run_time "ENV and the class's fragment_cache_keys", free: "they fill the elements, which the type leaves untyped"
    observed_by "fragment_keys_conformance"

    TYPE = "(untyped key) -> ::Array[untyped]"
    gives KEY, TYPE, by: [KEY]

    # The keys the conformance asked for, in order: a text, a list, nil, and
    # a Hash of a route.
    SEEN = { "classes" => %w[Array Array Array Array], "sizes" => [3, 4, 2, 3] }.freeze

    def self.write(page)
      page.observed(**SEEN.transform_keys(&:to_sym))
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      lean.decide "agrees", lean.list(seen.fetch("classes").map { lean.string(_1) }), lean.list(seen.fetch("sizes")),
        about: "Each key was an Array, with the parts that the model gives it."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "", rbs: "class Shelf\n  def combined_fragment_cache_key: #{TYPE}\nend\n")
      probe.accepts "shelf.combined_fragment_cache_key(\"card\").size", shelf: "::Shelf", as: "::Integer"
      probe.refuses "shelf.combined_fragment_cache_key(\"card\")", shelf: "::Shelf", as: "::String"
    end
  end
end
