# frozen_string_literal: true

require "minitest/autorun"
require_relative "config_control"

class ConfigControlTest < Minitest::Test
  def changes(fragment, source)
    Sigfactory::Redefined.definitions({ "config/sigfactory.rb" => fragment, "bin/shop" => source })
      .select { _1.path == "bin/shop" }.map(&:label)
  end

  def test_equal_obligations_different_classification
    original, alternative = ConfigControl.fragment(["ERB::Util gives a string"])
    assert_equal Sigfactory::Plain.withdrawn(original), Sigfactory::Plain.withdrawn(alternative)
    assert_equal ["run of a template"], changes(original, "Shop.new.run")
    assert_empty changes(alternative, "Shop.new.run")
    assert_equal ["run of a template"], changes(alternative, "ERB.new(text).run")
  end

  def test_shipped
    sentences = GammaSplit.hypotheses
    a, b = ConfigControl.fragment(sentences)
    assert_nil ConfigControl.template_state(a)
    assert_equal({}, ConfigControl.template_state(b))
    assert_equal sentences, Sigfactory::Plain.withdrawn(b).map(&:last)
    assert_equal 2, a.lines.zip(b.lines).count { |x, y| x != y }
  end
end
