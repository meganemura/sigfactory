# frozen_string_literal: true

# What the association writers contract does on a made-up run: it writes no
# signature, it names what the gem reads through, and it stops the run
# when the conformance saw another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "association_writers"

class AssociationWritersTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  SOURCES = { "lib/active_record/associations/association.rb" => { gem: "activerecord-0.0.0", sha256: "f" * 64 } }.freeze
  SEEN = Contracts::AssociationWriters::SEEN.transform_keys(&:to_sym)

  def test_it_raises_through_raise_on_type_mismatch_and_writes_no_signature
    text, = written("association_writers", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
    assert_equal [{ method: Contracts::AssociationWriters::RAISES, by: Contracts::AssociationWriters::BY }], Contracts::AssociationWriters.raises
  end

  # The gem names the same method when it asks whether the contract
  # stands, and hands over the same calls, so the names are one.
  def test_the_method_and_the_calls_are_the_ones_the_gem_asks_about
    require_relative "../../../../../lib/sigfactory/association_writes"
    assert_equal Sigfactory::AssociationWrites::RAISES, Contracts::AssociationWriters::RAISES
    assert_equal ["writer", *Sigfactory::AssociationWrites::MAKES, *Sigfactory::AssociationWrites::ASSIGNS], Contracts::AssociationWriters::CALLS
  end

  def test_another_answer_of_the_gems_stops_the_run
    seen = SEEN.merge("create! other": true)
    assert_raises(RuntimeError) { written("association_writers", text: BEFORE, sources: SOURCES, seen:) }
  end
end
