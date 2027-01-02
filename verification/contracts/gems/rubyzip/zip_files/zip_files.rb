# frozen_string_literal: true

# The contract of rubyzip's Zip::File.open: with no block it gives a new
# Zip::File, and with a block what the block gives. README.md beside this
# file says what it stands on.
#
# Boundary: this file names the method and its body, and nothing of the
# application. It loads no gem; zip_files_conformance.rb opens archives of
# its own.

require_relative "../../../contract"

module Contracts
  class ZipFiles < Contract
    about "Zip::File.open gives a new Zip::File where it has no block, and what its block gives where it has one."

    OPEN = "Zip::File::<<self#open"
    stands_on "rubyzip", "lib/zip/file.rb" => [
      "Zip::File::<<self#open: zf = ::Zip::File.new(file_name, create:                create,",
      "Zip::File::<<self#open: return zf unless block_given?",
      "Zip::File::<<self#open: yield zf"
    ]
    at_run_time "the file at the path", free: "a missing or damaged archive raises, and every other path gives the new Zip::File"
    observed_by "zip_files_conformance", on: :archives
    assumes "no file of the application gives Zip::File.open or Zip::File.new another body"

    TAKES = "(untyped file_name, ?create: untyped, ?restore_ownership: untyped, ?restore_permissions: untyped, " \
            "?restore_times: untyped, ?compression_level: untyped, ?suppress_extra_fields: untyped)"
    # The block's overload comes first, so that a call with a block never
    # takes the one that gives the archive.
    TYPE = "[A] #{TAKES} { (::Zip::File) -> A } -> A | #{TAKES} -> ::Zip::File"
    # Kernel#block_given? is private and Ruby's own. Another one could make
    # a call with a block give the archive.
    gives OPEN, TYPE, by: [OPEN], kept_names: ["block_given?"], makes: ["Zip::File"]

    # What each call of the conformance ended with.
    SEEN = { "made" => "archive", "read" => "archive", "missing" => "raised", "damaged" => "raised",
             "block" => "given", "block_takes" => "archive" }.freeze

    def self.write(page)
      page.observed(ends: SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("ends")
      lean.decide "agrees", lean.list(SEEN.keys.map { |call| lean.tuple(lean.string(call), lean.tag(seen.fetch(call))) }),
        about: "With no block each call gave a Zip::File or raised, and with one it gave what the block gave."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "module Shelf\nend\n", rbs: "module Zip\n  class File\n  end\nend\nmodule Shelf\n  def self.open: #{TYPE}\nend\n")
      probe.accepts 'Shelf.open("a.zip")', as: "::Zip::File"
      probe.refuses 'Shelf.open("a.zip")', as: "::String"
      probe.accepts 'Shelf.open("a.zip", create: true) { |zip| 1 }', as: "::Integer"
      probe.refuses 'Shelf.open("a.zip") { |zip| 1 }', as: "::Zip::File"
    end
  end
end
