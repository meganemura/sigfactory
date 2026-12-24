# frozen_string_literal: true

require "test_helper"
require "sigfactory/own_renders"

# Which calls of `render` run one that a class of the app writes, on a
# made-up presentation of a label: the plain class is one, and each way that
# may put a page of a controller behind the same words is not.
class OwnRendersTest < Minitest::Test
  LABEL = <<~RUBY
    class Labels::Presentation
      SIZES = %w[small large].freeze

      def initialize(parcel, context:)
        @parcel, @context = parcel, context
      end

      def render
        context.tag.b(parcel.weight)
      end

      private
        attr_reader :parcel, :context
        delegate :tag, to: :context

        private def text = "heavy"
    end
  RUBY
  CALL = "Labels::Presentation.new(parcel, context: self).render"

  def own?(label: LABEL, call: CALL, more: nil)
    texts = { "app/helpers/labels/presentation.rb" => label, "app/helpers/labels_helper.rb" => "module LabelsHelper\n  def label(parcel) = #{call}\nend\n",
              "app/controllers/parcels_controller.rb" => "class ParcelsController\n  def new = nil\n  before_action :find, only: [:new]\nend\n", "lib/more.rb" => more }
    pending = [Prism.parse(call).value]
    while (node = pending.pop)
      return Sigfactory::OwnRenders.new(texts.compact).own?(node) if node.is_a?(Prism::CallNode) && node.name == :render

      pending.concat(node.compact_child_nodes)
    end
  end

  def test_a_class_of_the_app_that_writes_render_runs_its_own
    assert own?
    assert own?(more: "class Labels::Small < Labels::Presentation\nend\n")
    assert own?(more: "class Labels::Presentation\n  def render = nil\nend\n")
  end

  def test_a_body_that_may_give_the_class_another_method_is_not_shown
    ["include Drawn", "extend Drawn", "prepend Drawn", "class << self\n    def new = ParcelsController\n  end", "def self.new(*) = ParcelsController.renderer",
     "define_method(name) { nil }", "alias_method :render, :draw", "alias render draw", "attr_reader :render", "delegate :render, to: :context",
     "delegate(*NAMES, to: :context)", "delegate :draw, to: :context, prefix: :render", "delegate(:draw) { nil }", "NAMES = draw(self)",
     "def draw\n    def render = nil\n  end", "draw", "ParcelsController.renderer"].each do |line|
      refute own?(label: LABEL.sub("  SIZES", "  #{line}\n  SIZES")), line
    end
  end

  def test_a_render_that_is_not_the_class_own_is_not_shown
    refute own?(label: LABEL.sub("def render\n", "def draw\n"))
    refute own?(label: LABEL.sub("def render\n", "def render\n    super\n"))
    refute own?(label: LABEL.sub("Presentation\n", "Presentation < ApplicationController\n"))
    refute own?(more: "class Mail::Presentation\n  def draw = nil\nend\n")
    refute own?(more: "class Mail::Presentation < ApplicationController\nend\n")
  end

  def test_a_name_used_in_another_way_is_not_shown
    ["Labels::Presentation.prepend(Drawn)", "keep(Labels::Presentation)", "Presentation = ParcelsController", "Labels::Presentation ||= ParcelsController",
     "Labels.const_set(:Presentation, ParcelsController)", "Labels.const_get(\"Presentation\")", "module Labels::Presentation\nend", "one = Labels::Presentation",
     "def Labels::Presentation.new = ParcelsController.renderer", "eval(\"Labels::Presentation = 1\")", "Labels::Presentation.new(1) do"].each do |line|
      refute own?(more: "#{line}\n"), line
    end
  end

  def test_a_new_that_every_class_has_is_not_shown
    ["class Class\n  def new(*) = ParcelsController.renderer\nend", "module Drawn\n  def new(*) = ParcelsController.renderer\nend", "def Object.new = 1",
     "class Drawn\n  Class.class_eval do\n    def new(*) = 1\n  end\nend", "Class.define_method(:new) { 1 }", "class Drawn\n  Object.define_singleton_method(\"new\") { 1 }\nend",
     "class Class\n  alias new allocate\nend", "Class.alias_method :new, :allocate"].each do |text|
      refute own?(more: "#{text}\n"), text
    end
    assert own?(more: "class Parcel\n  def self.new(*) = allocate\nend\n")
  end

  def test_another_receiver_is_not_shown
    ["Labels::Presentation.render", "Labels::Presentation.new(1).tap { _1 }.render", "drawn.render", "ActionController::Renderer.new(1).render(:show)",
     "Labels::Presentation.new(1, &drawn).render", "labels::Presentation.new(1).render(:show)"].each do |call|
      refute own?(call:), call
    end
  end
end
