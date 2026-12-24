# frozen_string_literal: true

# A helper module runs on a view, which answers the other helpers' methods and
# Rails' own, so a call of one has the type of what may answer it, also where
# an object was handed the view.
require "test_helper"

class HelperAnswersTest < Minitest::Test
  # What the interface of the asking helper says of the others' methods. A
  # second helper defines `both`, a controller gives `given` with helper_method,
  # a test defines `tested`, and code gives one view a `single` of its own.
  ANSWERS = {
    "plain" => "::String", "both" => "(::Integer | ::String)", "given" => "::Integer", "tested" => "(::Integer | ::String)", "single" => "untyped", "nothing" => "nil"
  }.freeze

  # What the object that holds the view delegates to it. `tag` with no
  # argument gives the builder of elements, and an element otherwise.
  CARD = {
    "plain" => "(*untyped, **untyped) ?{ (?) -> untyped } -> ::String", "link_to" => "(*untyped, **untyped) ?{ (?) -> untyped } -> ::ActiveSupport::SafeBuffer",
    "order_path" => "(*untyped, **untyped) ?{ (?) -> untyped } -> ::String",
    "tag" => "() -> ::ActionView::Helpers::TagHelper::TagBuilder | (*untyped, **untyped) ?{ (?) -> untyped } -> untyped",
    "single" => "(*untyped, **untyped) ?{ (?) -> untyped } -> untyped", "box" => "() ?{ (?) -> untyped } -> ::ActiveSupport::SafeBuffer"
  }.freeze

  FILES = {
    "app/controllers/pages_controller.rb" => "class PagesController < ActionController::Base\n  helper_method :given\n  def given = 1\nend\n",
    "app/helpers/words_helper.rb" => "module WordsHelper\n  def plain = \"a\"\n  def both = \"a\"\n  def tested = \"a\"\n  def single = \"a\"\n  def nothing = nil\nend\n",
    "app/helpers/numbers_helper.rb" => "module NumbersHelper\n  def both = 1\nend\n",
    "app/helpers/asking_helper.rb" => "module AskingHelper\n  def ask = plain\n  def show = Card.new(self).box\nend\n",
    "app/models/card.rb" => <<~RUBY,
      class Card
        attr_reader :context
        delegate :plain, :link_to, :order_path, :tag, :single, to: :context
        def initialize(context) = @context = context
        def box = tag.div("x")
      end
    RUBY
    "app/models/single.rb" => "class Single\n  def self.run(view) = view.define_singleton_method(:single) { 1 }\nend\n",
    "test/asking_helper_test.rb" => "require \"test_helper\"\nclass AskingHelperTest < ActionView::TestCase\n  def tested = 1\nend\n"
  }.freeze

  def test_what_a_view_answers_a_helper
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FILES.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      File.write(File.join(dir, "config/sigfactory.rb"), "#{File.read(File.join(dir, "config/sigfactory.rb"))}\nSigfactory.infer_types = true\n")
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, [out, err].join
      helper = File.read(File.join(dir, "sig/sigfactory/asking_helper.rbs"))
      view = helper[/^interface .*?^end$/m].to_s
      assert_equal ANSWERS, ANSWERS.keys.to_h { |name| [name, view[/def #{name}: .*\} -> (.*)$/, 1]] }
      assert_includes helper, "def ask: () ?{ (?) -> untyped } -> ::String"
      assert_includes helper, "def show: () ?{ (?) -> untyped } -> ::ActiveSupport::SafeBuffer"
      card = File.read(File.join(dir, "sig/sigfactory/card.rbs"))
      assert_equal CARD, CARD.keys.to_h { |name| [name, card[/def #{name}: (.*)$/, 1]] }
      # The kept decisions write the same signatures again.
      File.delete(File.join(dir, "sig/sigfactory/asking_helper.rbs"))
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      assert_equal helper, File.read(File.join(dir, "sig/sigfactory/asking_helper.rbs"))
    end
  end
end
