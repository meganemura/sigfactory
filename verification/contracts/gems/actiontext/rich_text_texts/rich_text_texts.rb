# frozen_string_literal: true

# The contract of the text of a rich text record: message.content.to_plain_text
# is a String, and "" where the record has no body.
# README.md beside this file says what it stands on.
#
# Boundary: this file names the method and its bodies, and nothing of the
# application. It loads no gem; rich_text_texts_conformance.rb calls it.

require_relative "../../../contract"
require_relative "../plain_text/plain_text"

module Contracts
  class RichTextTexts < Contract
    about "to_plain_text of a rich text record gives a String."
    after "plain_text"

    CONTENT_TEXT = "ActionText::Content#to_plain_text"
    stands_on "actiontext",
      "app/models/action_text/rich_text.rb" => ["ActionText::RichText#to_plain_text: body&.to_plain_text.to_s"],
      "lib/action_text/content.rb" => ["ActionText::Content#to_plain_text: render_attachments(with_full_attributes: false, &:to_plain_text).fragment.to_plain_text"],
      "lib/action_text/fragment.rb" => ["ActionText::Fragment#to_plain_text: @plain_text ||= PlainTextConversion.node_to_plain_text(source)"],
      "lib/action_text/plain_text_conversion.rb" => ["ActionText::PlainTextConversion#remove_trailing_newlines: text.chomp(\"\")"]
    at_run_time "the body of the record", guarded: "the booted app reads it with the reader of a column whose coder is Action Text's content (the library_rich_text gate). A text that answers body on a rich text takes the type away"
    at_run_time "the text of the content", guarded: "a String, by the bodies of the plain_text contract, which this one asks for again"
    observed_by "rich_text_texts_conformance"

    gives "ActionText::RichText#to_plain_text", "() -> ::String", calls: ["ActionText::RichText#body", CONTENT_TEXT, "ActionText::Content#render_attachments"],
      by: ["ActionText::RichText#to_plain_text", *%w[to_plain_text render_attachments].map { "ActionText::Content##{_1}" },
        *%w[to_plain_text replace update].map { "ActionText::Fragment##{_1}" }, *PlainText::CONVERSION],
      **PlainText::HELD, core: ["String#to_s", "NilClass#to_s", *PlainText::HELD.fetch(:core)], expands: "library_rich_text"

    SEEN = { rows: { "body" => %w[ActionText::Content String], "blank" => %w[ActionText::Content String], "none" => %w[NilClass String] } }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      rows = report.fetch("observations").fetch("rows")
      lean.decide "agrees", lean.list(rows.values.map { |body, text| lean.tuple(lean.string(body), lean.string(text)) }),
        about: "The text of a record with a body and of one with none was a String."
    end

    def self.examples(_probe, _report) = nil
  end
end
