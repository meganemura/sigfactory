# frozen_string_literal: true

# What the contract gives the gem: a Filename for a blob, and a String for
# each text of one. It puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "filenames"

class FilenamesTest < Minitest::Test
  include Contracts::ContractCase

  def test_the_gem_gets_a_filename_and_its_texts
    types = Contracts::Filenames.gives.to_h { [_1.fetch(:method), _1.fetch(:type)] }
    assert_equal "() -> ::ActiveStorage::Filename", types.delete("ActiveStorage::Blob#filename")
    assert_equal %w[sanitized to_s extension_with_delimiter base].to_h { ["ActiveStorage::Filename##{_1}", "() -> ::String"] }, types
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("filenames", text: "class ::Parcel\nend\n", sources: {}, seen: { classes: Contracts::Filenames::SEEN })
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
