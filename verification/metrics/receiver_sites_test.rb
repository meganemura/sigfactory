# frozen_string_literal: true

require "minitest/autorun"
require_relative "receiver_sites"

class ReceiverSitesTest < Minitest::Test
  def test_positions
    source = '雪 = []; 雪.each{}; if flag; 雪&.each() do end; end; 雪.each(1){}; other.each{}'
    sites = ReceiverSites.audit(source, Prism.parse(source).value)
    assert_equal 2, sites.size
    assert_equal source.byteindex("each"), sites.keys.first.last.last
  end

  def test_missing_extra_and_shifted
    source = "xs = []; xs.each{}"
    ["xs = []", source + "; xs.each{}", " " + source].each do |different|
      assert_raises(RuntimeError) { ReceiverSites.audit(source, Prism.parse(different).value) }
    end
  end

  def test_invalid
    assert_raises(RuntimeError) { ReceiverSites.ripper("def") }
  end
end
