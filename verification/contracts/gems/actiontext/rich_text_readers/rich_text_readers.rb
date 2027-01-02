# frozen_string_literal: true

# The contract of the readers that has_rich_text makes: message.body is an
# ActionText::RichText, stored or new, and message.body? says whether one
# with text is there. README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; rich_text_readers_conformance.rb runs
# the macro.

require_relative "../../../contract"

module Contracts
  class RichTextReaders < Contract
    about "The readers has_rich_text makes for a name: <name> is the record's rich text, stored or new, and <name>? is a bool."

    stands_on "actiontext", "lib/action_text/attribute.rb" => [
      "ActionText::Attribute#has_rich_text: def \#{name}",
      "ActionText::Attribute#has_rich_text: rich_text_\#{name} || build_rich_text_\#{name}",
      "ActionText::Attribute#has_rich_text: def \#{name}?",
      "ActionText::Attribute#has_rich_text: rich_text_\#{name}.present?",
      "ActionText::Attribute#has_rich_text: rich_text_class_name = encrypted ? \"ActionText::EncryptedRichText\" : \"ActionText::RichText\""
    ]
    stands_on "activerecord", "lib/active_record/associations/association.rb" => [
      "ActiveRecord::Associations::Association#target=: @target = target",
      "ActiveRecord::Associations::Association#inversed_from: self.target = record"
    ]
    stands_on "activesupport", "lib/active_support/core_ext/object/blank.rb" => ["Object#present?: !blank?"]
    at_run_time "the has_one that the readers read", guarded: "the booted app holds it, with the class of its records, and Active Record's own methods read and build it " \
      "(the rich_texts expansion). A text of the app that defines rich_text_<name> or build_rich_text_<name>, or that calls target= or inversed_from, takes the type away"
    at_run_time "what present? of the rich text gives", guarded: "RichText hands it to its text without markup, and Object's present? ends with `!`, which gives a bool. " \
      "A text of the app that defines a present? takes the type away"
    observed_by "rich_text_readers_conformance"

    GENERATOR = "ActionText::Attribute#has_rich_text"
    # These put a record in an association with no question of its class.
    TARGETS = %w[target= inversed_from].map { "ActiveRecord::Associations::Association##{_1}" }.freeze
    READER = { generator: GENERATOR, expands: "rich_texts", shape: "()", writers: TARGETS.map { _1.split("#").last } }.freeze
    # The first read builds a record with no row, on a saved model too.
    gives "%{model}#%{reader}", "() -> (::%{text} & ::%{text}::_Unsaved)", by: [GENERATOR, *TARGETS], defined_by: 'def #{name}', kept_names: %w[rich_text_%{reader} build_rich_text_%{reader}], **READER
    gives "%{model}#%{reader}?", "() -> bool", by: [GENERATOR, "Object#present?", *TARGETS], defined_by: 'def #{name}?', kept_names: %w[rich_text_%{reader} present?], **READER

    # The class that the reader and the predicate gave: on a new record, on
    # one with a text, on one read again, and on one with a blank text.
    SEEN = { rows: { "new" => %w[FalseClass ActionText::RichText], "written" => %w[TrueClass ActionText::RichText], "stored" => %w[TrueClass ActionText::RichText],
                     "blank" => %w[FalseClass ActionText::RichText] } }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      rows = report.fetch("observations").fetch("rows")
      lean.decide "agrees", lean.list(SEEN[:rows].keys.map { |key| lean.tuple(*rows.fetch(key).map { lean.string(_1) }) }),
        about: "On each record the predicate gave true or false and the reader a rich text."
    end

    def self.examples(_probe, _report) = nil
  end
end
