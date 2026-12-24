# frozen_string_literal: true

# The contract of the methods of Active Support that ask a value a question
# and give the value back or say yes or no: `title.presence` gives the
# title or nil, `role.presence_in(ROLES)` too, and `host.in?(HOSTS)` true or
# false. README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; kept_values_conformance.rb calls them.

require_relative "../../../contract"

module Contracts
  class KeptValues < Contract
    about "presence and presence_in give the value they are asked of, or nil, and in? gives true or false for a list, a range, a hash, a set, or a text."
    # core_ext gives Object's blank? and present? first.
    after "core_ext"

    BLANK_FILE = "lib/active_support/core_ext/object/blank.rb"
    INCLUSION_FILE = "lib/active_support/core_ext/object/inclusion.rb"
    stands_on "activesupport",
      "lib/active_support/core_ext/object/blank.rb" => ["Object#presence: self if present?"],
      "lib/active_support/core_ext/object/inclusion.rb" => [
        "Object#in?: another_object.include?(self)", "Object#in?: another_object.cover?(self)",
        "Object#presence_in: in?(another_object) ? self : nil"
      ]
    at_run_time "what present? and in? answer", free: "presence and presence_in only test the answer, and give the value itself or nil on either way"
    at_run_time "the list that in? is asked about", guarded: "the type says bool for an Array, a Range, a Hash, a Set, and a String alone; an object of a class of the app that answers include? itself keeps the skeleton's type, " \
      "and a text of the app that defines include? or cover? on one of the five takes the type away"
    observed_by "kept_values_conformance"
    assumes "no file of the application defines presence, presence_in, or in? again on a class whose value it asks; the gem withholds the type there where a checked file does",
      "a gem's class below Array, Range, Hash, Set, or String answers include? with true or false"

    ASKED = %w[::Array[untyped] ::Range[untyped] ::Hash[untyped,\ untyped] ::Set[untyped] ::String].freeze
    ASKS = %w[Array#include? Range#cover? Hash#include? Set#include? String#include?].freeze

    gives "Object#presence", "() -> self?", by: "Object#presence"
    gives "Object#presence_in", "(untyped another_object) -> self?", by: ["Object#presence_in", "Object#in?"]
    gives "Object#in?", "(#{ASKED.join(" | ")} another_object) -> bool | (untyped another_object) -> untyped", by: "Object#in?", core: ASKS, closed: true

    # What the conformance must see: whether each value came back as the
    # same object, and what in? gave for a member and for another.
    KEPT = {
      "text" => "self", "empty text" => "nil", "spaces" => "nil", "list" => "self", "empty list" => "nil", "zero" => "self",
      "nil" => "nil", "false" => "nil", "true" => "self", "a bare object" => "self"
    }.freeze
    INSIDE = { "Array" => [true, false], "Range" => [true, false], "Hash" => [true, false], "Set" => [true, false], "String" => [true, false] }.freeze
    SEEN = {
      "kept" => KEPT, "inside" => INSIDE, "kept_inside" => %w[self nil],
      "files" => { "presence" => BLANK_FILE, "presence_in" => INCLUSION_FILE, "in?" => INCLUSION_FILE }
    }.freeze

    def self.write(page)
      page.observed(**SEEN)
      # The contract on a controller's params declares presence too, and RBS
      # takes a method once: the one that writes first writes it.
      left = page.wrote("strong_parameters") ? gives.reject { _1.fetch(:method) == "Object#presence" } : gives
      page.add("class ::Object\n#{left.map { "  def #{_1.fetch(:method).delete_prefix("Object#")}: #{_1.fetch(:type)}\n" }.join}end\n")
    end

    # Lean holds what each call gave, and the written returns, to the
    # model of the three bodies.
    def self.certify(lean, report, signatures)
      seen = report.fetch("observations")
      kept = [*seen.fetch("kept").values, *seen.fetch("kept_inside")].map { lean.string(_1) }
      inside = seen.fetch("inside").map { |asked, (member, other)| lean.tuple(lean.string(asked), lean.tuple(member.to_s, other.to_s)) }
      written = %w[presence presence_in].map { lean.string(signatures.returns("Object", _1).to_s) }
      lean.decide "agrees", lean.list(kept), lean.list(inside), lean.list(written),
        about: "each value came back as itself or as nil, in? told a member from another, and the written returns are the value or nil."
    end

    def self.examples(probe, _report)
      probe.accepts "text.presence", text: "::String", as: "::String?"
      probe.accepts "text.presence || \"-\"", text: "::String?", as: "::String"
      probe.accepts "text.presence_in(texts)", text: "::String", texts: "::Array[::String]", as: "::String?"
      probe.accepts "text.in?(texts)", text: "::String", texts: "::Array[::String]", as: "bool"
      probe.refuses "text.presence", text: "::String", as: "::String"
      probe.refuses "text.presence(1)", text: "::String", as: "::String?", because: "Ruby::UnexpectedPositionalArgument"
    end
  end
end
