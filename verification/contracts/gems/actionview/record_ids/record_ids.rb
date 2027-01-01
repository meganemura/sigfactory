# frozen_string_literal: true

# The contract of dom_id, the id that a page gives the element of a
# record: it gives a String for every record and class. README.md beside
# this file says what it stands on.
#
# Boundary: this file names the method and its body, and nothing of the
# application. It loads no gem; record_ids_conformance.rb calls the method.

require_relative "../../../contract"

module Contracts
  class RecordIds < Contract
    about "dom_id gives a String for a record, for one with no key, and for a class, with a prefix or without."

    OWNER = "ActionView::RecordIdentifier"
    stands_on "actionview", "lib/action_view/record_identifier.rb" => [
      "ActionView::RecordIdentifier#dom_id: \"\#{dom_class(record_or_class, prefix)}\#{JOIN}\#{record_id}\"",
      "ActionView::RecordIdentifier#dom_id: dom_class(record_or_class, prefix || NEW)",
      "ActionView::RecordIdentifier#dom_class: prefix ? \"\#{prefix}\#{JOIN}\#{singular}\" : singular"
    ]
    at_run_time "the key and the name of the record", free: "they stand inside a text with interpolation, which is a String whatever they are"
    at_run_time "ActionView::RecordIdentifier::NEW", assumed: "it holds the text \"new\" of Action View, which is neither nil nor false"
    observed_by "record_ids_conformance"

    # dom_class gives the name alone where it gets no prefix, and the name
    # is the model's to choose. dom_id never calls it so, but a dom_class of
    # the application's own may give anything.
    TYPE = "(untyped record_or_class, ?untyped prefix) -> ::String"
    gives "#{OWNER}#dom_id", TYPE, by: ["#{OWNER}#dom_id", "#{OWNER}#dom_class"], calls: ["#{OWNER}#dom_class"]

    # What each call gave: a String, or the name of another class.
    SEEN = { "a saved record" => "String", "a saved record with a prefix" => "String", "a new record" => "String", "a new record with a prefix" => "String", "a class" => "String", "a class with a prefix" => "String", "a prefix of false" => "String", "a name that is no String" => "String" }.freeze
    # The call of the model that each row makes: whether the record has a
    # key, and whether the prefix is neither nil nor false.
    CALLS = { "a saved record" => [true, false], "a saved record with a prefix" => [true, true], "a new record" => [false, false], "a new record with a prefix" => [false, true], "a class" => [false, false], "a class with a prefix" => [false, true], "a prefix of false" => [false, false], "a name that is no String" => [false, false] }.freeze

    def self.write(page)
      page.observed(given: SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      given = report.fetch("observations").fetch("given")
      rows = CALLS.map { |call, asked| lean.tuple(*asked, lean.tag(given.fetch(call) == "String" ? "text" : "other")) }
      lean.decide "agrees", lean.list(rows), about: "Each call gave the String that the model gives."
    end

    def self.examples(_probe, _report) = nil
  end
end
