# frozen_string_literal: true

# The contract of a stored file's name: filename of a blob gives Active
# Storage's Filename, and to_s, sanitized, base, and extension_with_delimiter of one give
# a String. README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; filenames_conformance.rb asks names of
# its own.

require_relative "../../../contract"

module Contracts
  class Filenames < Contract
    about "filename of a blob gives an ActiveStorage::Filename, and to_s, sanitized, base, and extension_with_delimiter of one give a String."

    NAME = "ActiveStorage::Filename"
    stands_on "activestorage",
      "app/models/active_storage/blob.rb" => ["ActiveStorage::Blob#filename: ActiveStorage::Filename.new(self[:filename])"],
      "app/models/active_storage/filename.rb" => [
        "ActiveStorage::Filename#initialize: @filename = filename",
        ["ActiveStorage::Filename#sanitized: @filename.encode(Encoding::UTF_8, invalid: :replace, undef: :replace, replace: \"�\").strip.tr(\"\\u{202E}\\u{0000}%$|:;/<>?*\\\"\\t\\r\\n\\\\\", \"-\")", "ActiveStorage::Filename#sanitized: @filename.encode(Encoding::UTF_8, invalid: :replace, undef: :replace, replace: \"�\").strip.tr(\"\\u{202E}%$|:;/<>?*\\\"\\t\\r\\n\\\\\", \"-\")", "ActiveStorage::Filename#sanitized: @filename.encode(Encoding::UTF_8, invalid: :replace, undef: :replace, replace: \"�\").strip.tr(\"\\u{202E}%$|:;/\\t\\r\\n\\\\\", \"-\")"],
        "ActiveStorage::Filename#to_s: sanitized.to_s",
        ["ActiveStorage::Filename#base: File.basename sanitized, extension_with_delimiter", "ActiveStorage::Filename#base: File.basename @filename, extension_with_delimiter"],
        ["ActiveStorage::Filename#extension_with_delimiter: File.extname sanitized", "ActiveStorage::Filename#extension_with_delimiter: File.extname @filename"]
      ]
    at_run_time "@filename", guarded: "initialize alone writes it. A write of the app's, by name or by a name its text does not give, takes the types away."
    at_run_time "the text a filename holds", free: "encode, strip, and tr of a String give a String, and nil or a value with no encode raises"
    observed_by "filenames_conformance"
    assumes "a value handed to ActiveStorage::Filename.new that is no String has no encode"

    TEXT = "() -> ::String"
    SANITIZED = ["#{NAME}#initialize", "#{NAME}#sanitized"].freeze
    CORE = ["String#encode", "String#strip", "String#tr"].freeze
    HELD = { variables: ["@filename"] }.freeze
    gives "ActiveStorage::Blob#filename", "() -> ::#{NAME}", by: ["ActiveStorage::Blob#filename"], makes: [NAME]
    gives "#{NAME}#sanitized", TEXT, by: SANITIZED, core: CORE, **HELD
    gives "#{NAME}#to_s", TEXT, by: ["#{NAME}#to_s", *SANITIZED], calls: ["#{NAME}#sanitized"], core: [*CORE, "String#to_s"], **HELD
    gives "#{NAME}#extension_with_delimiter", TEXT, by: ["#{NAME}#extension_with_delimiter"], core: ["File::<<self#extname"]
    gives "#{NAME}#base", TEXT, by: ["#{NAME}#base"], core: ["File::<<self#basename"]

    # The class of what each call of the conformance gave.
    SEEN = { "filename" => "name", "to_s" => "text", "sanitized" => "text", "base" => "text", "extension_with_delimiter" => "text",
             "to_s_of_an_empty_name" => "text", "to_s_of_a_name_in_another_encoding" => "text", "to_s_of_no_name" => "raised" }.freeze

    def self.write(page)
      page.observed(classes: SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("classes")
      lean.decide "agrees", lean.list(SEEN.keys.map { |call| lean.tuple(lean.string(call), lean.tag(seen.fetch(call))) }),
        about: "A blob gave a Filename, and each text of one was a String."
    end

    def self.examples(_probe, _report) = nil
  end
end
