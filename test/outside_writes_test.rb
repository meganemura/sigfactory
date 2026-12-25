# frozen_string_literal: true

require "test_helper"

# Which instance variables other code may leave without a value while a method
# of their object runs.
class OutsideWritesTest < Minitest::Test
  CARD = "class Card\n  def show = @top\n  def wipe\n    @top = nil\n  end\n%s\nend\n"

  def open?(text, more = "", owner: "::Card", controllers: [], written: [], any: false, published: false)
    files = { "app/a.rb" => text }
    code = Sigfactory::Assigned::Code.new(files)
    Sigfactory::OutsideWrites.new(code, files, { "app/b.rb" => more }, controllers.to_set, written.to_set, published:).open?(owner, "@top", any:)
  end

  def test_a_method_that_empties_it_and_who_can_call_it
    card = format(CARD, "")
    refute open?(card)
    refute open?(card, "Other.new.show")
    ["card.wipe", "card&.wipe", "card.public_send(:wipe)", "after_save \"wipe\"", "card.wipe += 1", "card.wipe ||= 1"].each { |more| assert open?(card, more), more }
    assert open?(format(CARD, "  def clear = wipe"), "card.clear")
    refute open?(format(CARD, "  def clear = wipe"), "card.show")
    assert open?(format(CARD, "  attr_writer :top"), "card.top = nil")
    assert open?(format(CARD, "  def to_s = wipe.to_s"))
    assert open?(card, published: true)
    refute open?(card.sub("  def wipe", "  private\n\n  def wipe"), published: true)
  end

  def test_a_write_that_leaves_a_value
    text = "class Card\n  def fill\n    @top = 1\n  end\nend\n"
    assert open?(text, "card.fill")
    refute open?(text, "card.fill", written: [["app/a.rb", 3, "@top"]])
    assert open?(text, "card.fill", written: [["app/a.rb", 3, "@top"]], any: true)
    refute open?("class Card\n  def initialize\n    @top = nil\n  end\nend\n", "card.initialize_all")
  end

  def test_a_block_and_a_name_of_the_variable
    assert open?("class Card\n  def keep = @later = -> { @top = nil }\nend\n")
    assert open?("class Card\n  def show = @top\nend\n", "card.instance_variable_set(\"@top\", nil)")
    refute open?("class Card\n  def show = @top\nend\n", "card.instance_variable_set(\"@base\", nil)")
  end

  def test_a_class_below_and_a_module
    assert open?("class Card\n  def show = @top\nend\nclass Low < Card\n  def drop\n    @top = nil\n  end\nend\n", "card.drop")
    assert open?("module Dropping\n  def drop\n    @top = nil\n  end\nend\nclass Card\n  include Dropping\nend\n", "card.drop")
  end

  def test_who_can_run_an_action_with_no_callback
    text = "class CardsController\n  def show = @top\nend\n"
    ask = lambda do |more, own = text|
      files = { "app/a.rb" => own }
      Sigfactory::OutsideWrites.new(Sigfactory::Assigned::Code.new(files), files, { "app/b.rb" => more }, Set["::CardsController"], Set.new).runs?("::CardsController", "show")
    end
    ["card.show", "CardsController.new", "redirect_to(action: :show)", "CardsController.action(:show)", "show"].each { |more| refute ask.(more), more }
    ["CardsController.new.show", "it = CardsController.new\nit.show", "it = CardsController.new\nit.public_send(:show)", "it = kind_controller.new\nit&.show", "controller.show", "@controller.send(\"show\")"].each { |more| assert ask.(more), more }
    assert ask.("card.show", "class CardsController\n  def show = Board.new(self)\nend\n")
  end

  # A query runs code that may hold the controller by a way no text shows.
  def test_a_variable_that_a_call_of_the_controller_leaves_alone
    text = "class CardsController\n  before_action :wipe\n%s\n  def show = @top\n  def wipe = @top = nil\n  def leave = wipe\nend\n"
    still = lambda do |own, more = ""|
      files = { "app/a.rb" => format(text, own) }
      Sigfactory::OutsideWrites.new(Sigfactory::Assigned::Code.new(files), files, { "app/b.rb" => more }, Set["::CardsController"], Set.new).still?("::CardsController", "@top")
    end
    log = "class Log\n  def note(what) = \"no #{"\#{what}"} here\"\nend\n"
    assert still.("")
    ["  prepend_before_action :leave", "  skip_before_action :wipe, only: :show"].each { |own| assert still.(own), own }
    ["card.top = nil", "card.show", "# card.wipe", "#{log}Log.new.note(\"wipe\")"].each { |more| assert still.("", more), more }
    ["  before_action { wipe }", "  def later = -> { leave }", "  attr_writer :top\n  def low(card) = card.top = nil", "  around_action :wipe", "  layout :wipe", "  helper_method :leave"].each { |own| refute still.(own), own }
    ["card.wipe", "card&.leave", "card.leave ||= 1", "card.instance_eval(\"x = 1; wipe\")", "NAMES = %i[wipe]", "NAME = \"leave\"", "Log.new.note(\"wipe\")", "#{log}Log.new.note(:wipe)",
     log.sub("here\"", "here\" + send(what)") + "Log.new.note(\"wipe\")", log.sub("no \#{what} here", "\#{what}") + "Log.new.note(\"wipe\")", "#{log}#{log.sub("(what)", "(*what)")}Log.new.note(\"wipe\")"].each do |more|
      refute still.("", more), more
    end
  end

  def test_a_controller_is_reached_by_its_own_code
    text = "class CardsController\n%s  def show = @top\n  def wipe\n    @top = nil\n  end\nend\n"
    ask = ->(more, other = "card.wipe") { open?(format(text, more), other, owner: "::CardsController", controllers: ["::CardsController"]) }
    refute ask.("")
    assert ask.("  helper_method :wipe\n")
    assert ask.("  def hand = Board.new(self)\n")
    assert ask.("  before_action { Board.new(self) }\n")
    assert open?(format(text, ""), "card.wipe", owner: "::CardsController")

    # A page, a helper, or a test holds the controller.
    ["controller.show", "card.wipe\ncontroller.action_name", "controller.send(:show)"].each { |more| refute ask.("", more), more }
    ["controller.wipe", "@controller.wipe", "controller&.send(:wipe)", "view.controller.wipe", "controller.send(name)", "controller.instance_exec { wipe }", "controller.tap { |one| one.wipe }",
     "held = controller\nheld.wipe", "Board.new(controller)\ncard.wipe", "controller.method(:wipe).call", "page(inline: \"<% controller.wipe %>\")", "controller.wipe ||= 1"].each { |more| assert ask.("", more), more }
  end

  # A def counts by itself, and a block outside of a def may run on any object
  # of the class that its file writes, or, in a module, of any class.
  def test_a_text_that_hands_on_another_self_says_nothing_of_a_controller
    text = "class CardsController\n%s  def show = @top\n  def wipe\n    @top = nil\n  end\nend\n%s"
    ask = ->(own: "", beside: "") { open?(format(text, own, beside), "card.wipe", owner: "::CardsController", controllers: ["::CardsController"]) }
    refute ask.()
    refute ask.(beside: "class Pack\n  def packed = [self].pack(\"m\")\nend\ndef plain = 1\n")
    refute ask.(beside: "module Turns\n  def self.run = Board.new(self)\nend\n")
    assert ask.(beside: "def keep = Board.new(self)\n")
    assert ask.(beside: "module Turns\n  def keep = Board.new(self)\nend\n")
    assert ask.(beside: "module Turns\n  included { Board.new(self) }\nend\n")
    assert ask.(beside: "module Turns\n  def self.turn(kind) = kind.before_action { Board.new(self) }\nend\n")
    assert ask.(own: "  def self.turn = before_action { Board.new(self) }\n")
    assert ask.(own: "  define_method(:hand) { Board.new(self) }\n")
    assert ask.(own: "  def hand = [1].each { Board.new(self) }\n")

    # One that the class's own list of defs leaves out.
    ["  if ENV[\"A\"]\n    def hand = Board.new(self)\n  end\n", "  with_options(a: 1) do\n    def hand = Board.new(self)\n  end\n", "  include(Module.new do\n    def hand = Board.new(self)\n  end)\n",
     "  def hand = Board.new(self)\n  def hand = 1\n"].each { |own| assert ask.(own:), own }
    assert ask.(beside: "class Low < CardsController\n  if ENV[\"A\"]\n    def hand = Board.new(self)\n  end\nend\n")
    refute ask.(beside: "class Pack\n  if ENV[\"A\"]\n    def packed = [self].pack(\"m\")\n  end\nend\n")
    assert open?(format(text, "", ""), "class CardsController\n  def hand = Board.new(self)\nend\ncard.wipe", owner: "::CardsController", controllers: ["::CardsController"])
  end
end
