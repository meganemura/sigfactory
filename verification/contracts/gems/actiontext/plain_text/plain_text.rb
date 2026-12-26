# frozen_string_literal: true

# The contract of the text of rich text without its markup:
# message.body.to_plain_text is a String.
# README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; plain_text_conformance.rb calls them.

require_relative "../../../contract"

module Contracts
  class PlainText < Contract
    about "to_plain_text of a rich text's content, and of a fragment of it, gives a String."

    stands_on "actiontext",
      "lib/action_text/content.rb" => [
        "ActionText::Content#to_plain_text: render_attachments(with_full_attributes: false, &:to_plain_text).fragment.to_plain_text",
        "ActionText::Content#render_attachments: content = fragment.replace(ActionText::Attachment.tag_name) do |node|"
      ],
      "lib/action_text/fragment.rb" => [
        "ActionText::Fragment#to_plain_text: @plain_text ||= PlainTextConversion.node_to_plain_text(source)",
        "ActionText::Fragment#replace: node.replace(replacement_node.to_s) if node != replacement_node", "ActionText::Fragment#update: self.class.new(source)"
      ],
      "lib/action_text/plain_text_conversion.rb" => [
        ["ActionText::PlainTextConversion#node_to_plain_text: end.then(&method(:remove_trailing_newlines))",
         "ActionText::PlainTextConversion#node_to_plain_text: remove_trailing_newlines(plain_text_for_node(node))"], "ActionText::PlainTextConversion#remove_trailing_newlines: text.chomp(\"\")"
      ]
    at_run_time "the rule for each kind of node", guarded: "the booted app defines no plain_text_for_ method beside the ones of Action Text's own file (the library_plain_text gate). " \
      "The last body calls chomp on the text of the whole, which gives a String for a String and raises for a value that has no chomp"
    at_run_time "the text that an attachment of the app gives", free: "it is written in the document, and the text of the document is read after"
    observed_by "plain_text_conformance"

    CONVERSION = %w[node_to_plain_text remove_trailing_newlines].map { "ActionText::PlainTextConversion##{_1}" }.freeze
    # The module extends itself, so a def on its own object stands ahead of
    # the def that is read here.
    ASKED = CONVERSION.map { _1.sub("#", "::<<self#") }.freeze
    HELD = { core: ["String#chomp", *ASKED], closed: true, library_value: true, expands: "library_plain_text" }.freeze
    gives "ActionText::Fragment#to_plain_text", "() -> ::String", by: ["ActionText::Fragment#to_plain_text", *CONVERSION], keeps: "@plain_text", **HELD
    gives "ActionText::Content#to_plain_text", "() -> ::String", calls: ["ActionText::Content#render_attachments"],
      by: [*%w[to_plain_text render_attachments].map { "ActionText::Content##{_1}" }, *%w[to_plain_text replace update].map { "ActionText::Fragment##{_1}" }, *CONVERSION], **HELD

    SEEN = { classes: %w[String] }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      classes = report.fetch("observations").fetch("classes")
      lean.decide "agrees", lean.list(classes.map { lean.string(_1) }), about: "the text of each document was a String, as the last step of its body gives."
    end

    def self.examples(_probe, _report) = nil
  end
end
