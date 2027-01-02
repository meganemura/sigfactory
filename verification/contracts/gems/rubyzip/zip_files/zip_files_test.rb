# frozen_string_literal: true

# The pipeline only checks the observation and writes nothing; another
# answer of the gem stops the run.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "zip_files"
require_relative "../../../../pipeline/chain"

class ZipFilesTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  SOURCES = { "lib/zip/file.rb" => { gem: "rubyzip-0.0.0", sha256: "a" * 64 } }.freeze
  SEEN = Contracts::ZipFiles::SEEN

  def test_the_pipeline_only_checks_the_observation
    text, report = written("zip_files", text: BEFORE, sources: SOURCES, seen: { ends: SEEN })
    assert_equal BEFORE, text
    assert_equal 2, Contracts::ZipFiles.probe(text, report.merge(written: true))
  end

  def test_another_answer_of_the_gem_stops_the_run
    assert_raises(RuntimeError) { written("zip_files", text: BEFORE, sources: SOURCES, seen: { ends: SEEN.merge("read" => "other") }) }
  end

  def test_the_shipped_type_holds_what_a_call_with_no_block_gave
    seen = SEEN.values_at("made", "read").map { { "archive" => "Zip::File" }.fetch(_1) }
    assert_shipped_type_holds "zip_files", "Zip::File::<<self#open", seen
  end
end
