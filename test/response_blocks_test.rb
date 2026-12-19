# frozen_string_literal: true

require "test_helper"

# Action Controller keeps the blocks of respond_to and of the calls on
# its collector, and runs the one it picks with `call`, so a write in
# such a block lands on the controller. Every other block may run with
# another self, so its writes count on every class.
class ResponseBlocksTest < Minitest::Test
  def names(text, responders: Set["ParcelsController"])
    Sigfactory::Outline.variable_sets(text, responders:, formats: Set.new(Sigfactory::Outline::RESPONSE_FORMATS)).map(&:first).uniq
  end

  def controller(body)
    "class ParcelsController < ApplicationController\n  def index\n#{body}\n  end\nend\n"
  end

  def test_the_format_blocks_of_respond_to_write_on_the_controller
    text = controller("respond_to do |format|\n  @a = 1\n  format.html { @b = 2 }\n  format.json do |variant|\n    @c = 3\n  end\nend")
    assert_empty names(text)
    assert_equal %w[@a @b @c], names(text, responders: Set.new).sort
  end

  def test_other_blocks_keep_their_writes_on_every_class
    [
      ["respond_to do |format|\n  format.html { [1].each { @x = 1 } }\nend", "@x"],
      ["respond_to do |format|\n  format.html.phone { @x = 1 }\nend", "@x"],
      ["respond_to do |format|\n  other.html { @x = 1 }\nend", "@x"],
      ["respond_to do |format|\n  format = other\n  format.html { @x = 1 }\nend", "@x"],
      ["respond_to do |format, more|\n  format.html { @x = 1 }\nend", "@x"],
      ["respond_to(:html) { |format| @x = 1 }", "@x"],
      ["self.respond_to { |format| @x = 1 }", "@x"],
      ["respond_to do |format|\n  if ok\n    format.html { @x = 1 }\n  end\nend", "@x"],
      ["respond_to(&handler)\nhandler = proc { @x = 1 }", "@x"],
      ["respond_to do |format|\n  format.instance_exec { @x = 1 }\nend", "@x"],
      ["respond_to do |format|\n  format.any { @x = 1 }\nend", "@x"],
      ["respond_to do |format|\n  format.define_singleton_method(:html) { @x = 1 }\nend", "@x"]
    ].each do |body, name|
      assert_includes names(controller(body)), name, body
    end
  end

  def test_a_class_that_is_not_a_responder_keeps_its_writes
    text = "class Parcel\n  def show\n    respond_to { |format| format.html { @x = 1 } }\n  end\nend\n"
    assert_equal %w[@x], names(text)
  end

  def test_a_def_outside_the_class_or_on_a_singleton_keeps_its_writes
    text = "class ParcelsController\n  def self.index\n    respond_to { |format| format.html { @x = 1 } }\n  end\nend\n"
    assert_equal %w[@x], names(text)
  end
end
