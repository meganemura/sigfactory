# frozen_string_literal: true

require "test_helper"
require "sigfactory/stand_ins"

class StandInsTest < Minitest::Test
  HELD = ["ActiveRecord::Promise", "Jbuilder", "JbuilderTemplate"].freeze

  def named?(*texts) = Sigfactory::StandIns.named?(texts.each_with_index.to_h { |text, at| ["app/#{at}.rb", text] }, HELD)

  def test_a_text_that_names_such_a_class_as_code_may_make_an_object_of_it
    ["Jbuilder.new", "KIND = Jbuilder", "class Row < Jbuilder\nend", "class Jbuilder\nend", "include ActiveRecord\nPromise.new", "Object.const_get(\"Jbuilder\")", "Object.const_get(:Jbuilder)",
     "eval(\"Jbuilder.new\")", "eval(\"\#{name} = Jbuilder.new\")", "render inline: \"<% go Jbuilder.new if %>\"", "Jbuilder.new ("].each { |text| assert named?(text), text }
  end

  def test_what_only_spells_the_name_makes_none
    ["# Jbuilder.new", "test \"Jbuilder fragments use the store and do not write\"", "ActiveRecord::Base\nrun(\"return new Promise((resolve) => { go() })\")", "JbuilderRow.new", "\"jbuilder\""].each { |text| refute named?(text), text }
  end

  def test_a_module_that_a_class_takes_makes_none_where_it_keeps_self
    mix = "JbuilderTemplate.prepend(Bounded)"
    refute named?(mix, "module Bounded\n  def go(key) = read(key) { @context.go(key).tap { 1 } }\nend")
    ["module Bounded\n  def go = Box.new.put(self)\nend", "module Bounded\n  def go = tap { |it| put(it) }\nend", "module Bounded\n  def go = method(:to_s)\nend", "module Bounded\n  def go = 1\n  include Other\nend",
     "module Bounded\n  def go = 1\nend\nBounded = Other", "module Bounded\n  def go = 1\nend\nmodule Shop\n  module Bounded\n  end\nend", ""].each { |text| assert named?(mix, text), text }
    assert named?("JbuilderTemplate.prepend(Bounded, *others)", "module Bounded\nend")
    assert named?("JbuilderTemplate.prepend(Bounded).new", "module Bounded\nend")
    assert named?("def kind = JbuilderTemplate.prepend(Bounded)", "module Bounded\nend")
  end
end
