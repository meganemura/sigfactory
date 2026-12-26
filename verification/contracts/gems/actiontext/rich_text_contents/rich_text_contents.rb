# frozen_string_literal: true

# The contract of a column whose coder is Action Text's content, as the
# body of a rich text is: it reads as an ActionText::Content, or nil.
# README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. The gem writes the type on the column's reader where
# the booted app holds the coder (Reflect.rich_text?, Signatures.loaded).
# It loads no gem; rich_text_contents_conformance.rb reads a column.

require_relative "../../../contract"

module Contracts
  class RichTextContents < Contract
    about "A serialized column whose coder is ActionText::Content reads as an ActionText::Content, or nil where it holds no value."

    stands_on "actiontext", "lib/action_text/serialization.rb" => ["ActionText::Serialization#load: new(content) if content"]
    stands_on "activerecord", "lib/active_record/type/serialized.rb" => [
      "ActiveRecord::Type::Serialized#deserialize: coder.load(super)",
      "ActiveRecord::Type::Serialized#default_value?: value == coder.load(nil)",
      "ActiveRecord::Type::Serialized#serialize: super coder.dump(value)"
    ]
    stands_on "activemodel", "lib/active_model/type/helpers/mutable.rb" => ["ActiveModel::Type::Helpers::Mutable#cast: deserialize(serialize(value))"]
    at_run_time "the coder of the column", guarded: "the booted app holds ActionText::Content itself there, and its load is the one of this file"
    at_run_time "the new of the content", guarded: "the texts of the app are read on each run for a method that may answer it, as for each step here"
    observed_by "rich_text_contents_conformance"

    LOADER = "ActionText::Serialization#load"
    forwards LOADER, by: [LOADER, *%w[deserialize default_value? serialize].map { "ActiveRecord::Type::Serialized##{_1}" }, "ActiveModel::Type::Helpers::Mutable#cast"]

    # The class that a read gave, by what was written, before the save and after.
    SEEN = { rows: { "text" => %w[ActionText::Content ActionText::Content], "content" => %w[ActionText::Content ActionText::Content], "number" => %w[ActionText::Content ActionText::Content],
                     "empty" => %w[ActionText::Content ActionText::Content], "nil" => %w[NilClass NilClass] } }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      rows = report.fetch("observations").fetch("rows")
      lean.decide "agrees", lean.list(SEEN[:rows].keys.map { |key| lean.tuple(key == "nil" ? "false" : "true", *rows.fetch(key).map { lean.string(_1) }) }),
        about: "A column that was given a value read as a content, and one that was given nil read as nil."
    end

    def self.examples(_probe, _report) = nil
  end
end
