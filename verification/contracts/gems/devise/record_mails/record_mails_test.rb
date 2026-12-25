# frozen_string_literal: true

# What the record_mails contract does on a made-up run: it leaves the
# signatures as they are, and stops when no conformance ran or the
# conformance saw another answer. And that it names every method by which
# the gem's readers of definitions take a computed name for a definer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "record_mails"
require_relative "../../../../../lib/sigfactory/redefined"

class RecordMailsTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Letter\nend\n"
  # Made-up evidence, for a run with no lock and no archives.
  SOURCES = { "lib/devise.rb" => { gem: "devise-0.0.0", sha256: "d" * 64 }, "lib/devise/models/authenticatable.rb" => { gem: "devise-0.0.0", sha256: "e" * 64 } }.freeze
  SEEN = Contracts::RecordMails::SEEN

  def test_the_signatures_stay
    text, = written("record_mails", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
  end

  def test_no_conformance_leaves_the_signatures_as_they_are
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("record_mails", text: BEFORE)
  end

  def test_another_answer_stops_the_run
    assert_raises(RuntimeError) { written("record_mails", text: BEFORE, sources: SOURCES, seen: SEEN.merge("setting" => false)) }
  end

  # The other definers are macros of Rails and of Ruby's library, which make
  # what they make on the class they are called on.
  def test_each_definer_of_ruby_is_called
    read = Sigfactory::Redefined
    own = Class.new.then { |on| on.methods + on.private_methods + Class.private_instance_methods + Module.new.private_methods + Module.new.methods }
    listed = read::NAMED_DEFINERS + read::EVALS + read::SENDS + read::METHOD_OBJECTS + read::BODIES + read::CODE_RUNNERS + Sigfactory::ClosedWorld::MIXERS
    assert_empty (listed & own).map(&:to_s) - Contracts::RecordMails::METHODS
  end
end
