# frozen_string_literal: true

require "test_helper"
require "sigfactory/guarded"
require "sigfactory/guarded/readings"

# A change in any one answer can allow a write on a path the last walk
# could rule out. Each walk also fills three collections for later checks.
class GuardReadingsTest < Minitest::Test
  def setup
    @kept = Sigfactory::Guarded::Readings.new
    @changed = nil
    @walks = 0
  end

  def read(text)
    current = Sigfactory::Guarded::Questions.new(
      made: ->(_, _) { @changed == :made },
      above: ->(_, _) { @changed == :above },
      raising: ->(_) { @changed == :raising },
      pages: ->(_, _) { @changed == :pages ? { "cart" => nil } : {} },
      framed: -> { Sigfactory::FrameWrites::Place.new(label: "cart", blocks: true) if @changed == :framed }
    )
    roomless, single, loaded = [], {}, {}
    notes = @kept.read([text], current, roomless, single, loaded) do |questions|
      @walks += 1
      questions.made.call("Cart", :load)
      questions.above.call("Cart", "show")
      questions.raising.call("total")
      questions.pages.call("Cart", "@item")
      questions.framed.call
      roomless << :one
      single[["cart.rb", "@item"]] = Set[42]
      loaded["cart"] = { "@item" => "Item" }
      [:note]
    end
    [notes, roomless, single, loaded]
  end

  def test_the_answer_is_checked_again_with_each_reader
    %i[made above raising pages framed].each do |changed|
      @changed = nil
      read("cart")
      before = @walks
      read("cart")
      assert_equal before, @walks
      @changed = changed
      read("cart")
      assert_equal before + 1, @walks, changed
    end
  end

  def test_walks_when_the_inputs_cannot_be_saved
    values = Hash.new { [] }
    2.times { read(values) }
    assert_equal 2, @walks
  end

  def test_restores_the_collections_and_notices_an_in_place_edit
    text = +"cart"
    notes, roomless, single, loaded = read(text)
    notes.clear
    roomless.clear
    single.values.first.clear
    loaded.values.first.clear
    assert_equal [[:note], [:one], { ["cart.rb", "@item"] => Set[42] }, { "cart" => { "@item" => "Item" } }], read(text)
    assert_equal 1, @walks
    text << "!"
    read(text)
    assert_equal 2, @walks
    text.replace("cart")
    read(text)
    assert_equal 2, @walks
  end
end
