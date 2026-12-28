# frozen_string_literal: true

require "test_helper"
require "sigfactory/void_results"
require "hegel"

# Which methods have a value that no code reads, as Workspace asks it.
class VoidResultsTest < Minitest::Test
  include Hegel::Syntax::Methods
  V = Sigfactory::VoidResults
  HOLDS = {
    "::Shop" => [V::RECORD], "::ShopsController" => [V::ACTION, V::LIMITS, V::RESPONDS], "::Found" => [V::ACTION], "::ShopJob" => [V::JOB], "::Shop::OtherJob" => [V::JOB], "::ShopChannel" => [V::CHANNEL], "::AddShops" => []
  }.freeze

  # The names of the methods of the owner that are void, of those asked.
  def dropped(text, *names, owner: "::Shop", action: false, arounds: [], related: nil, hidden: false, through: V::RUNS_ACTION, **others)
    line = 0
    asked = names.map { |name| V::Asked.new(owner: owner, name: name, singleton: false, places: [["a.rb", text.lines.index { _1.match?(/def #{Regexp.escape(name)}(?!\w)/) }.to_i + 1]], hidden: hidden, action: action, through: through, arounds: arounds) }
    reader = V.new({ "a.rb" => text }.merge(others.fetch(:texts, {})), others.fetch(:pages, {}), others.fetch(:words, []), ->(name, above) { HOLDS.fetch(name, []).include?(above) }, others.fetch(:types, {}), **others.slice(:owned, :mixed, :classes))
    reader.dropped(asked, related || ->(one, other) { one == other && HOLDS.key?(one) }).map(&:name)
  end

  def record(body, **options) = dropped("class Shop\n  def run = tick\n#{body}\nend\n", "run", **options) == ["run"]

  def controller(body, **options) = dropped("class ShopsController\n  def show = tick\n#{body}\nend\n", "show", owner: "::ShopsController", action: true, **options) == ["show"]

  def test_a_route_can_drop_the_result_of_a_helper_it_does_not_include_on_the_api_class
    asked = V::Asked.new(owner: "::Shop", name: "halt!", singleton: false, places: [["shop.rb", 2]], hidden: false, action: false, through: V::RUNS_ACTION, arounds: [])
    check = lambda do |body, helpers = Set["::Shop#halt!"]|
      texts = { "shop.rb" => "module Shop\n  def halt! = error!\nend", "api.rb" => "class Orders\n  get do\n#{body}\n  end\nend" }
      reader = V.new(texts, {}, [], ->(*) { false })
      reader.dropped([asked], ->(one, other) { one == other }, helpers:)
    end
    assert_equal [asked], check.("halt!; ok")
    assert_empty check.("halt!; ok", Set.new)
    assert_equal [asked], check.('halt!; public_send("check_#{name}")')
    ["ok", "halt!", "log(halt!); ok", "halt!; send(:halt!)", "halt!; send(name)", 'halt!; public_send("halt#{suffix}")'].each do |body|
      assert_empty check.(body), body
    end
  end

  # `LIST = class Shop ... end` takes the value of the last statement.
  def test_the_last_statement_of_a_class_whose_own_value_is_taken
    text = "class Shop\n  def run = tick\nend\n%s\n"
    given = ["class Shop\nrun\nend", "class Shop\n1\nclass << self\nrun\nend\nend", "module Desk\nclass Shop\nrun\nend\nend", "LIST = class Shop\nrun\n1\nend",
             "LIST = class Shop\nrun\nend", "p(class Shop\n1\nclass << self\nrun\nend\nend)", "def go = Module.new { class << self\nrun\nend }"].map do |code|
      dropped(format(text, code), "run", related: ->(_, _) { true }) == ["run"]
    end
    assert_equal [true, true, true, true, false, false, false], given
  end

  def test_a_statement_with_another_after_it_drops_the_value
    [
      "def go\n run\n 1\nend", "def go\n run if ready\n 1\nend", "def go\n unless ready then 2 else run end\n 1\nend",
      "def go\n case kind when 1 then run end\n 1\nend", "def go\n begin\n run\n rescue ArgumentError\n run\n ensure\n run\n end\n 1\nend",
      "def go\n while ready\n run\n end\n 1\nend", "def initialize = run", "def go\n (run)\n 1\nend", "def go\n self.run\n 1\nend",
      "def go\n shop.run\n 1\nend", "def go\n begin\n run\n rescue\n 1\n else\n 2\n end\n 1\nend"
    ].each { assert record(_1), _1 }
  end

  def test_every_other_place_reads_it
    [
      "def go\n a = run\n 1\nend", "def go\n say(run)\n 1\nend", "def go\n run.to_s\n 1\nend", "def go\n run && 2\n 1\nend", "def go\n if run then 2 end\n 1\nend",
      "def go\n @a ||= run\n 1\nend", "def go\n { a: run }\n 1\nend", "def go\n \"\#{run}\"\n 1\nend", "def go\n list.map { run }\n 1\nend", "def go\n yield run\n 1\nend",
      "def go\n while run do 1 end\n 1\nend", "def go\n -> { run }\n 1\nend", "def go\n !run\n 1\nend", "def go\n case run when 1 then 2 end\n 1\nend", "def go\n shop&.run ? 1 : 2\n 1\nend",
      "def go(a = run)\n 1\nend", "def go\n return run, 1\nend", "def go\n run and return\n 1\nend", "def go\n [run]\n 1\nend", "def go\n self.run ||= 1\n 1\nend"
    ].each { refute record(_1), _1 }
  end

  def test_an_assignment_gives_its_right_side_and_not_what_the_writer_returns
    writer = ->(body) { dropped("class Shop\n  def name=(value) = tick(value)\n#{body}\nend\n", "name=") == ["name="] }
    [
      "def go\n self.name = 1\n 1\nend", "def go = self.name = 1", "def go\n a = (self.name = 1)\n a\nend", "def go = say(shop.name = 1)", "def go = shop&.name = 1", "def go\n return self.name = 1\nend"
    ].each { assert writer.(_1), _1 }
    [
      "def go = send(:name=, 1).to_s", "def go = public_send(\"name=\", 1)", "def go = method(:name=)", "def go = self.name = 1\ndef name=(value) = super.to_s", "alias call name="
    ].each { refute writer.(_1), _1 }

    # attr_writer and mattr_accessor write no def.
    made = V::Asked.new(owner: "::Shop", name: "name=", singleton: false, places: [], hidden: false, action: false, through: V::RUNS_ACTION, arounds: [])
    macro = lambda do |text|
      reader = V.new({ "a.rb" => "class Shop\n  attr_writer :name\n  attr_accessor :size\n#{text}\nend\n" }, {}, [], ->(_name, _above) { false }, {})
      reader.dropped([made, made.with(name: "size")], ->(one, other) { one == other }).map(&:name)
    end
    assert_equal ["name="], macro.("def go = self.name = 1\ndef run\n size\n 1\nend")
    assert_empty macro.("def go = self.name = 1\ndef ask = send(:name=, 1)")
    assert_empty macro.("def go = self.name = 1\ndef name=(value) = super.to_s")
    assert_empty macro.("def go = 1")

    item = ->(body) { dropped("class Shop\n  def []=(key, value) = tick(value)\n#{body}\nend\n", "[]=") == ["[]="] }
    assert item.("def go = (self[1] = 2).to_s")
    refute item.("def go = self.[]=(1, 2).to_s")
  end

  def test_a_name_that_something_may_run_reads_it
    [
      "def go\n method(:run)\n 1\nend", "def go\n send(\"run\")\n 1\nend", "def go\n list.map(&:run)\n 1\nend",
      "delegate :run, to: :shop", "def go\n tick\n run\n 1\nend\nmemoize def run = tick", "alias_method :other, :run", "def go\n instance_eval(\"a = run\")\n run\n 1\nend"
    ].each { refute record(_1), _1 }
  end

  # No checker follows such a call, so its value is untyped there and a void
  # method refuses nothing.
  def test_a_call_that_computes_the_name_says_nothing
    go = "def go\n run\n 1\nend\n"
    ["send(name).to_s", "public_send(name).to_s", "method(name).to_proc", "send(\"r\" + rest).to_s", "send(\"\#{a}un\").to_s", "instance_eval(text).to_s"].each { assert record("#{go}def ask(shop, name) = shop.#{_1}"), _1 }
    assert record("#{go}create!(name: \"\#{a}_run\")")
    # A text that is run spells its own words.
    refute record("#{go}class_eval \"def \#{name} = run.to_s\"")
  end

  def test_a_call_with_a_receiver_runs_no_private_method_and_the_arguments_must_fit
    go = "def go\n run\n 1\nend\n"
    refute record("#{go}def ask(shop) = shop.run.to_s")
    assert record("#{go}def ask(shop) = shop.run.to_s", hidden: true)
    refute record("#{go}def ask = self.run.to_s", hidden: true)
    refute record("#{go}def ask(shop) = shop.send(:run).to_s", hidden: true)
    assert record("#{go}def ask(shop) = shop.run(1).to_s")
    assert record("#{go}def ask(shop) = shop.run(a: 1).to_s"), "the def takes no argument at all"
    ["(*all)", "(**all)", "(...)"].each { refute record("#{go}def ask#{_1 == "(...)" ? _1 : ""}\n shop.run#{_1}.to_s\nend"), _1 }

    given = "class Shop\n  def run(more) = tick\n  def go\n    run(1)\n    1\n  end\n%s\nend\n"
    ["run(a: 1).to_s", "run(**all).to_s", "run(*all).to_s"].each { assert_empty dropped(format(given, "  def ask = #{_1}"), "run"), _1 }
    assert_equal ["run"], dropped(format(given, "  def ask = shop.run.to_s"), "run")
  end

  def test_a_value_that_leaves_by_another_way_is_read
    refute record("def go\n list.each { return run }\n 1\nend")
    refute record("def go\n -> { return run }\n 1\nend")
    # Two defs on a line cannot be told apart.
    refute record("def go; run; 1; end; def other = run")
  end

  def test_a_name_written_elsewhere_may_be_sent_to_a_controller
    [
      "class Peek\n  def go(page) = page.send(:show)\nend\n", "class Peek\n  def go(page) = page.public_send(\"show\")\nend\n",
      "class Peek\n  def go(pages) = pages.map(&:show)\nend\n", "class Peek\n  delegate :show, to: :page\nend\n"
    ].each { |text| refute controller("", texts: { "b.rb" => text }), text }
    assert controller("", texts: { "b.rb" => "get \"a\", to: \"shops#show\"\nresources :shops, only: :show\n" })
  end

  def test_a_template_reads_what_it_shows
    body = "def go\n run\n 1\nend"
    assert record(body, pages: { "a.erb" => "run\n@output_buffer" })
    refute record(body, pages: { "a.erb" => "@output_buffer.append=( run ); @output_buffer" })
    refute record(body, pages: { "a.erb" => "run" })
    refute record(body, words: ["<%= run %>"])
  end

  def test_a_method_that_gives_its_value_is_asked_first
    ring = "class Shop\n  def one = two\n  def two = three\n  def three\n    return one if ready\n  end\n"
    assert_equal %w[one two three], dropped("#{ring}end\n", "one", "two", "three")
    assert_empty dropped("#{ring}  def go\n    a = one\n    1\n  end\nend\n", "one", "two", "three")
    assert_equal %w[one], dropped("class Shop\n  def one = two\n  def two = tick\n  def go\n    a = two\n    one\n    1\n  end\nend\n", "one", "two")
  end

  def test_a_method_that_nothing_names_stays
    refute record("")
  end

  def test_a_macro_of_rails_drops_the_value_and_its_conditions_read_it
    assert record("before_save :run")
    assert record("after_commit :run, on: :create")
    assert record("def go\n run\n 1\nend\nskip_before_action :other")
    refute record("before_save :other, if: :run")
    refute record("before_save :run, unless: :run")
    refute record("before_action :run"), "a model has no before_action of Rails'"
    refute record("before_save :run\ndef self.before_save(name) = send(name).to_s")
    assert record("def self.go\n before_save :run\n 1\nend"), "a def that the class runs"
    refute record("other.before_save :run")
    text = "module Found\n  extend ActiveSupport::Concern\n  included do\n    before_action :run\n  end\n  def run = tick\nend\n"
    assert_equal ["run"], dropped(text, "run", owner: "::Found")
    assert_equal ["run"], dropped(text.sub("included do", "prepended do"), "run", owner: "::Found")
  end

  def callback(body, **options) = dropped("class ShopsController\n  def halt = tick\n#{body}\nend\n", "halt", owner: "::ShopsController", hidden: true, **options) == ["halt"]

  def test_a_block_that_rails_runs_and_whose_value_it_drops
    [
      "before_action { halt }", "before_action do\n 1\n halt\nend", "before_action -> { halt }, only: :show", "after_action(only: :show) { halt }", "before_action { halt if ready }",
      "rescue_from(Missing) { halt }", "rescue_from Missing, with: -> { halt }", "rescue_from Missing, with: ->(error) { halt }", "rate_limit to: 1, within: 2, with: -> { halt }",
      "rate_limit to: 1, with: :halt, only: :show"
    ].each { assert callback(_1), _1 }
    [
      "before_action { say(halt) }", "before_action(halt) { 1 }", "before_action { |at = halt| 1 }", "before_action -> { 1 }, if: -> { halt }", "rate_limit to: 1, by: -> { halt }", "rate_limit to: 1, by: :halt",
      "rate_limit to: 1, with: -> { 1 }, if: -> { halt }", "rate_limit to: 1, if: :halt", "rate_limit(-> { halt })", "def self.rate_limit(with:) = keep(with.call)\n rate_limit with: -> { halt }", "keep -> { halt }",
      "other.before_action { halt }", "before_action(&keep { halt })", "before_action { list.map { halt } }"
    ].each { refute callback(_1), _1 }
    assert record("before_save { run }")
    refute record("rate_limit with: -> { run }"), "a model holds no rate_limit of Rails'"
  end

  # MimeResponds#respond_to gives what the block of the format gives.
  def test_the_blocks_of_respond_to_give_its_value
    go = ->(body, rest = "\n 1") { "def go\n #{body}#{rest}\nend" }
    assert callback(go.("respond_to do |format|\n format.html { halt }\n format.json { halt if ready }\n end"))
    assert callback(go.("respond_to { |format| format.any(:js, :xml) { halt } }"))
    assert callback(go.("respond_to do |format|\n format.html\n format.json { 1\n halt }\n end"))
    refute callback(go.("respond_to { |format| format.html { halt } }", "")), "go gives it, and nobody says who reads go"
    [
      "a = respond_to { |format| format.html { halt } }", "respond_to { |format| format.html { say(halt) } }", "respond_to { |format| format.html(halt) { 1 } }", "respond_to { |format| other.html { halt } }",
      "respond_to { |format| format.html { |variant| halt } }", "respond_to { |format| format = keep\n format.html { halt } }", "respond_to { |format| format.html.phone { halt } }", "respond_to(:js) { |format| format.html { halt } }",
      "respond_to { |format| list.each { |format| format.html { halt } } }", "respond_to { |format| format.send(name) { halt } }", "respond_to { |format = keep| format.html { halt } }", "page.respond_to { |format| format.html { halt } }"
    ].each { refute callback(go.(_1)), _1 }
    refute callback("#{go.("respond_to { |format| format.html { halt } }")}\ndef respond_to = keep(yield)")
    show = "class ShopsController\n  def halt = tick\n  def show\n    respond_to { |format| format.html { halt } }\n  end\nend\n"
    found = [["halt", 2, false], ["show", 3, true]].map { |name, line, action| V::Asked.new(owner: "::ShopsController", name: name, singleton: false, places: [["a.rb", line]], hidden: !action, action: action, through: V::RUNS_ACTION, arounds: []) }
    reader = V.new({ "a.rb" => show }, {}, [], ->(name, above) { HOLDS.fetch(name, []).include?(above) })
    assert_equal %w[halt show], reader.dropped(found, ->(one, other) { one == other }).map(&:name)
  end

  # Ruby runs the body a class holds under the name, however it came there.
  def test_a_macro_that_the_app_makes_is_not_the_one_of_rails
    uses = { "before_action" => "before_action { halt }", "rescue_from" => "rescue_from(Missing) { halt }", "rate_limit" => "rate_limit to: 1, with: -> { halt }" }
    uses.each do |name, use|
      [
        "def self.#{name}(*) = keep(yield)", "class << self\n alias #{name} keep\nend", "class << self\n alias_method :#{name}, :keep\nend", "singleton_class.alias_method :#{name}, :keep",
        "define_singleton_method(:#{name}) { |*, &block| keep(block) }", "class << self\n define_method(\"#{name}\") { |*, &block| keep(block) }\nend", "class_eval \"def self.#{name}(*) = keep(yield)\"",
        "%w[#{name}].each { |one| define_singleton_method(one) { |*, &block| keep(block) } }", "NAME = :#{name}\n define_singleton_method(NAME) { |*, &block| keep(block) }"
      ].each { |made| refute callback("#{made}\n #{use}"), made }
      assert callback("define_singleton_method(:other) { 1 }\n #{use}")
      refute callback("extend Held\n #{use}", texts: { "b.rb" => "module Held\n  alias #{name} keep\nend\n" })
    end
    answers = "def go\n respond_to { |format| format.html { halt } }\n 1\nend\n"
    ["alias respond_to keep", "define_method(:respond_to) { |*| keep(super()) }"].each { refute callback("#{answers}#{_1}"), _1 }
    refute callback("def go\n halt\n 1\nend\ndef ask = params[:halt]\nalias params keep")
    ["def go = handler_for_rescue(error).call(error).to_s", "def self.handler_for_rescue(*) = keep(super)"].each { refute callback("rescue_from(Missing) { halt }\n#{_1}"), _1 }
    refute callback("rate_limit to: 1, with: -> { halt }\ndef rate_limiting(**) = keep(super)"), "Rails gives what `with:` gives"
    refute controller("define_method(:process_action) { |*| keep(super()) }"), "it may read what the action gives"
  end

  # A template that no reading compiles, or a script that is no Ruby.
  def test_a_text_that_is_not_read_as_code_asks_an_object
    refute controller("", words: ["<%= ShopsController.new.show %>"])
    refute controller("", words: ["- page&.show"])
    refute controller("", words: ["<%= PAGE.show %>"])
    assert controller("", words: ["<%= Page.show %>"]), "a class, and an action is no method of one"
    assert controller("", words: ["show the list"])
    refute record("def go\n run\n 1\nend", words: ["run the list"])
  end

  def test_a_key_of_the_request_names_no_method
    go = "def go\n halt\n 1\nend\n"
    assert callback("#{go}def ask = params[:halt]")
    ["def ask = options[:halt]", "def ask = params.dig(:halt)", "def ask = page.params[:halt]", "def ask = params[:halt]\ndef params = keep"].each { refute callback("#{go}#{_1}"), _1 }
    refute record("def go\n run\n 1\nend\ndef ask = params[:run]")
  end

  def test_an_action_needs_no_caller_and_is_read_on_the_controller_alone
    assert controller("")
    assert controller("before_action :go, only: :show\n rate_limit to: 1, only: %i[show]\n after_action(only: [:show]) { 1 }\ndef go = tick")
    assert controller("def go\n render :show\n 1\nend\ndef gone\n redirect_to action: :show\nend")
    other = "def go\n other.show.to_s\n 1\nend"
    assert controller(other), "no code hands a controller on, so the object is none"
    %w[itself dup self.itself].each { refute controller(other.sub("other", _1)), _1 }
    refute controller("def go\n show.to_s\n 1\nend")
    assert controller(other.sub("other.show", "Order.show")), "a class, and an action is no method of one"
    assert controller(other.sub("show", "show(1)")), "an action takes no argument"
    refute controller("", texts: { "b.rake" => "task(:go) { a = ShopsController.new.show }\n" })
    ["class Home < ShopsController\nend", "class Base < ShopsController\nend\nclass Home < Base\nend", "Home = ShopsController", "Home = Class.new(ShopsController)"].each do |text|
      refute controller("", texts: { "b.rb" => "#{text}\ntask(:go) { a = Home.new.show }\n" }), text
    end
    { ["::Order"] => true, ["(::Order | nil)", "singleton(::ShopsController)"] => true, ["::Array[untyped]"] => true, ["untyped"] => true, ["untyped", "::ShopsController"] => false, ["::ShopsController"] => false,
      ["::Object"] => false, ["::_Shown"] => false, ["(::Order & ::Shown)"] => false }.each do |types, kept|
      assert_equal kept, controller(other, types: { ["a.rb", 4, "show"] => types }), types.inspect
    end
    refute controller("def go\n a = show\n 1\nend")
    refute controller("def go = show")
    help = { "b.rb" => "module Help\n  def go = controller.show\nend\n" }
    refute controller("", texts: help)
    assert controller("", texts: help, types: { ["b.rb", 2, "show"] => ["untyped"] }), "its value is untyped there, whatever it is"
    refute controller("", texts: help, types: { ["b.rb", 2, "show"] => ["::ShopsController"] })
    refute controller("", texts: { "b.rb" => "class Below < ShopsController\n  def show\n    a = super\n  end\nend\n" })
    assert controller("", texts: { "b.rb" => "class Below < ShopsController\n  def show\n    super\n    1\n  end\nend\n" })
    assert controller("", texts: { "b.rb" => "class Other\n  def go\n    a = show\n  end\nend\n" })
  end

  # `@stories.show(story)` in a file that the checker does not read.
  def test_a_receiver_that_names_no_controller_reads_no_action
    ["a = @shops.show", "a = shops(:one).show", "shops.each { |shop| a = shop.show }", "a = Shop.first.show", "a = Shop.new.show", "a = [1].show", "shop = Shop.first\na = shop.show", "link(controller: controller_name)\na = @shops.show # ShopsController"].each do |text|
      assert controller("", texts: { "test/b.rb" => text }), text
      assert controller("", pages: { "b.erb" => text }), text
    end
    ["a = @controller.show", "a = subject.show", "a = described_class.new.show", "a = kind.new.show", "open { |c| a = c.show }", "open { a = _1.show }", "open { a = it.show }", "a = shop.controller.show", "a = shop.send(:controller).show", "a = env[\"action_controller.instance\"].show"].each do |text|
      refute controller("", texts: { "test/b.rb" => text }), text
    end
  end

  def test_a_controller_that_code_hands_on_may_stand_under_any_name
    use = { "b.rake" => "a = @shops.show\n" }
    ["def go = Shop.new(self)", "def go\n @a = self\n 1\nend", "def go = self", "def go\n tap { |c| Shop.keep(c) }\n 1\nend", "def go = Shop.new(binding)", "before_action { |c| Shop.keep(c) }", "before_action { Shop.keep(_1) }",
     "before_action Shop.new", "before_action :go, if: ->(c) { Shop.keep(c) }", "layout proc { |c| Shop.keep(c) }", "before_action { Shop.keep(self) }", "def go\n yield self\n 1\nend"].each do |body|
      refute controller(body, texts: use), body
    end
    ["def go\n self.class.name\n 1\nend", "def self.go = Shop.new(self)", "before_action { |controller| controller.go }\n def go = tick", "before_action { Shop.keep(params) }", "def go\n [1].each { |c| Shop.keep(c) }\n 1\nend"].each do |body|
      assert controller(body, texts: use), body
    end
    ["Shop.new(ShopsController.new)", "Shop.new(controller)", "keep = controller", "ShopsController.class_eval { def go = Shop.new(self) }", "a.binding.receiver", "a.instance_variable_get(:@_controller)", "ObjectSpace.each_object { Shop.keep(_1) }",
     "@a = env[\"action_controller.instance\"]", "describe(ShopsController) { let(:a) { described_class.new } }", "describe(ShopsController) { keep(subject) }",
     "class Other\n def go = Shop.new(self)\nend"].each do |text|
      assert_equal text.start_with?("class Other"), controller("", texts: use.merge("c.rb" => text)), text
    end
    route = "routes.each do |route|\n  controller = route.defaults[:controller]\n  keep(controller) if controller && \"\#{controller}\" != \"\"\nend\n"
    assert controller("", texts: use.merge("c.rb" => route)), "it is the name that a route gives"
    refute controller("", texts: use.merge("c.rb" => "#{route}controller = Shop.current"))
    refute controller("", texts: use.merge("c.rb" => "#{route}def go(controller) = keep(controller)"))
    refute controller("", texts: use, words: ["= render Shop.new(controller)"])
    assert controller("", texts: use, words: ["= controller.name"])
  end

  # Rails gives a controller's class a `new` with no argument alone, so the
  # class may go anywhere, and only such a `new` makes a controller.
  def test_a_new_object_of_a_class_that_is_not_known_may_be_a_controller
    use = { "b.rake" => "a = @shops.show\n" }
    ["k = ShopsController\na = k.new", "a = name.constantize.new", "a = [ShopsController].map(&:new)", "a = ShopsController.public_send(:new)", "a = ShopsController.method(:new).call", "a = Class.new(ShopsController).new",
     "a = kind.new(*list)", "a = kind.new(**options)", "K = kind\na = K.new", "class Home < ActionController::Base\nend\na = Home.new", "describe(ShopsController) { let(:a) { described_class.new } }",
     "class Shop\n  def make(kind) = keep(kind.new)\n  def go = make(ShopsController)\nend", "class Shop\n  def make(kind) = keep(kind.new)\n  def go = send(:make, Order)\nend"].each do |text|
      refute controller("", texts: use.merge("c.rb" => text)), text
    end
    ["a = kind.new(1)", "a = kind.new(name: 1)", "a = Order.new", "a = kinds.include?(ShopsController)", "describe(Order) { let(:a) { described_class.new } }",
     "class Shop\n  def make(kind) = keep(kind.new)\n  def go = make(Order)\nend", "module Plan\n  def self.make = kind.new\n  def self.kind = Kernel.const_get(\"Plan::\#{name}\")\nend"].each do |text|
      assert controller("", texts: use.merge("c.rb" => text)), text
    end
    refute controller("def self.build = new", texts: use)
    refute controller("def go = Shop.new(self.class.new)", texts: use)
    refute controller("def initialize(name) = super()", texts: use.merge("c.rb" => "a = kind.new(1)"))
  end

  def test_what_rails_hands_a_controller_to
    use = { "b.rake" => "a = @shops.show\n" }
    ["set_callback(:process_action, :before) { |c| Shop.keep(c) }", "before_action :go, if: Shop.new", "before_action :go, if: [Shop.new]", "before_action(&Shop.method(:keep))", "send(:before_action, Shop.new)",
     "with_options(only: :a) { |o| o.before_action Shop.new }", "protect_from_forgery with: Shop", "def self.check(it) = before_action(it)\n check Shop.new", "def go = Shop.new(presence)", "def go = Shop.new(try(:itself))",
     "def go\n with(a: 1) { |c| Shop.keep(c) }\n 1\nend", "def go\n eval(\"Shop.new(self)\")\n 1\nend"].each do |body|
      refute controller(body, texts: use), body
    end
    ["before_action :go, only: :show", "before_action :go, if: -> { ready? }", "protect_from_forgery with: :exception", "def self.check(**options) = before_action(:go, **options)\n check only: :show", "def go = try(:name)", "rate_limit to: 1, within: 1.minute"].each do |body|
      assert controller(body, texts: use), body
    end
    ["a = request.controller_instance", "a = view.instance_values", "a = controller.presence", "ShopsController.before_action Shop.new", "ActiveSupport.on_load(:action_controller) { |base| base.before_action { |c| Shop.keep(c) } }",
     "policy.script_src -> { Shop.keep(self) }", "Login.configure { owner { Shop.keep(self) } }", "class Shop\n  delegate_missing_to :controller\nend", "Shop.class_eval(\"\#{body}\")"].each do |text|
      refute controller("", texts: use.merge("c.rb" => text)), text
    end
    ["Shop.validate { errors }", "class Shop\n  after_create -> { Log.keep(self) }\nend", "class Shop\n  def self.name_it(name) = class_eval(\"def \#{name}; self.\#{name} = 1; end\")\nend"].each do |text|
      assert controller("", texts: use.merge("c.rb" => text)), text
    end
    ["= keep controller", "= render 'x', page: controller", "= render 'x', :page => controller", "= keep(controller.itself)"].each { refute controller("", texts: use, words: [_1]), _1 }
    ["# the controller, as in keep(controller)\na: 1", "data: { controller: 'form' }", "<div data-controller=\"form\">", "= controller.controller_name"].each { assert controller("", texts: use, words: [_1]), _1 }
  end

  def test_a_block_outside_every_class_may_run_on_a_controller
    ["policy.script_src -> { show }", "Login.configure { owner { self.show } }"].each { refute controller("", texts: { "c.rb" => _1 }), _1 }
    assert controller("", pages: { "c.erb" => "shops.each { show }" }), "a template's runs on its view"
  end

  # Rails runs these two hooks on Active Record's and Active Job's own base
  # class, and any other on an object that may be a controller.
  def test_a_load_hook_of_models_or_jobs_runs_on_no_controller
    use = { "b.rake" => "a = @shops.show\n" }
    ["(:active_record) { extend Lookup }", "(:active_job) { Shop.keep(self) }", "(:active_record) { require_relative 'records' }"].each do |hook|
      assert controller("", texts: use.merge("c.rb" => "ActiveSupport.on_load#{hook}")), hook
    end
    ["(:action_controller) { before_action { |c| Shop.keep(c) } }", "(:shops) { extend Lookup }", "(name) { extend Lookup }", "(:active_record, yield: true) { extend Lookup }",
     "(:active_record) { ShopsController.class_eval { def go = Shop.keep(self) } }", "(:active_record) { Shop.keep(ShopsController.new) }"].each do |hook|
      refute controller("", texts: use.merge("c.rb" => "ActiveSupport.on_load#{hook}")), hook
    end
  end

  # Self is an object of the class around it only where the name written
  # there is that class's own, and no code runs the text on another.
  def test_the_class_written_around_self_may_be_another
    use = { "b.rake" => "a = @shops.show\n" }
    hand = "def go = Shop.keep(self)"
    make = "def build = Shop.keep(new)"
    late = "module Watched\n #{hand}\nend\n"
    [
      "ActiveSupport.on_load(:active_record) do\n class ShopsController\n  #{hand}\n end\nend", "ActiveSupport.on_load(:active_record) do\n Watched = Module.new { #{hand} }\nend", "ActiveSupport.on_load(:active_record) do\n class << ShopsController\n  #{make}\n end\nend",
      "module Setup\n class << ShopsController\n  #{make}\n end\nend", "module Setup\n def ShopsController.build = Shop.keep(new)\nend", "module Setup\n def self.go(k)\n  class << k\n   #{make}\n  end\n end\nend", "module Setup\n ShopsController.define_method(:go) { Shop.keep(self) }\nend",
      "module Setup\n refine ShopsController do\n  #{hand}\n end\nend", "Desk = ShopsController\nclass Desk\n #{hand}\nend", "module Setup\n eval(\"class ShopsController; #{hand}; end\", TOPLEVEL_BINDING)\nend",
      "#{late}ShopsController.include(Watched)", "#{late}k = ShopsController\nk.include(Watched)", "#{late}k.send(:include, Watched)", "#{late}k.include(name)", "module Watched\n #{make}\nend",
      "class Object\n alias me itself\nend", "alias_method :hand, :tap", "alias_method :hand, name", "define_method(:hand, instance_method(:tap))", "class ShopsController\n class << self\n  alias make new\n end\nend", "alias first_do before_action", "alias page controller",
      "ActiveSupport.run_load_hooks(:active_record, page)\nActiveSupport.on_load(:active_record) { def go = Shop.keep(self) }"
    ].each { |text| refute controller("", texts: use.merge("c.rb" => text)), text }
    [
      "class Shop\n #{hand}\nend", "class Shop\n def self.build = Shop.keep(new)\nend", "#{late}Shop.include(Watched)\nclass Shop\nend", "class Shop\n class << self\n  #{make}\n end\nend", "list.include?(name)\nlist.include(name)", "alias one two", "module Setup\n class Row < Struct.new(:a)\n  #{hand}\n end\nend"
    ].each { |text| assert controller("", texts: use.merge("c.rb" => text)), text }
  end

  # A block or a method that another class wrote runs on the controller too.
  def test_a_block_kept_elsewhere_may_run_on_the_controller
    use = { "b.rake" => "a = @shops.show\n" }
    kept = { "c.rb" => "class Setup\n def self.keep(&block) = @block = block\n keep { Shop.go(self) }\nend\n" }
    ["define_method(:go, &Setup.block)", "def self.hook(&b) = define_method(:go, &b)\n hook(&Setup.block)", "rescue_from Oops, with: handler", "rescue_from Oops, **OPTS", "self.rescue_handlers += [[\"Oops\", Setup.block]]", "include Module.new(&Setup.block)"].each { |line| refute controller(line, texts: use.merge(kept)), line }
    ["class Setup\n def keep(&) = page.instance_exec(&)\n def go = keep { Shop.go(self) }\nend", "class Setup\n def keep(&block) = hold(&block)\n def hold(&block) = @b = block\n def go = keep { Shop.go(self) }\nend", "class Setup\n def self.keep(&b) = define_method(:go, &b)\n keep { Shop.go(self) }\nend", "class Setup\n keep { Shop.go(self) }\nend", "class Setup\n def self.keep = super\n keep { Shop.go(self) }\nend", "class Setup\n def self.keep(...) = hold(...)\n keep { Shop.go(self) }\nend", "class Setup\n define_method(:keep) { |&b| @b = b }\n def go = keep { Shop.go(self) }\nend",
     "class Setup\n def go = super { Shop.go(self) }\nend", "class Setup\n def each(&block) = @block = block\n def go = each { Shop.go(self) }\nend", "class Setup\n GO = -> { Shop.go(self) }\nend"].each { |text| refute controller("", texts: use.merge("c.rb" => text)), text }
    ["class Setup\n def keep(&) = lock.with_lock(&)\n def go = keep { Shop.go(self) }\nend", "class Setup\n def keep(&block) = hold(&block)\n def hold(&block) = block.call\n def go = keep { Shop.go(self) }\nend", "class Setup\n def self.keep = yield\n keep { Shop.go(self) }\nend", "class Setup\n def go = rows.each { Shop.go(self) }\nend", "class Setup < ApplicationRecord\n after_save { Shop.go(self) }\nend"].each { |text| assert controller("", texts: use.merge("c.rb" => text)), text }
    ["define_method(:me, &:itself)", "define_method(:go, Setup::GO)", "define_method(:go, other)", "send(:define_method, :go, other)", "send(:alias_method, :hand, :tap)", "class_eval(\"alias me itself\")", "class_eval(\"def me = self\")",
     "delegate :tap, to: :itself, prefix: :my", "delegate :itself, to: :shop, prefix: true", "delegate :tap, **OPTS", "delegate :name, to: :shop, **OPTS", "def_delegator :itself, :show, :me"].each { |line| refute controller(line, texts: use), line }
    ["define_method(:go) { 1 }", "define_method(:go, &:name)", "delegate :name, to: :shop", "send(:alias_method, :hand, :head)", "class_eval(\"def me = 1\")", "rescue_from Oops, with: :lost", "rate_limit to: 1, by: -> { request.ip }"].each { |line| assert controller(line, texts: use), line }
  end

  # A name that an alias, delegate, define_method, or a string gives another
  # body runs no block in place, however it is spelled.
  def test_a_block_method_with_another_body_may_keep_the_block
    use = { "b.rake" => "a = @shops.show\n" }
    kept = ->(store, call) { "class Setup\n class << self\n def keep(&b) = @block = b\n #{store}\n end\n #{call} { Shop.go(self) }\nend\n" }
    {
      "alias capture keep" => "capture", "alias_method :render, :keep" => "render", "alias each keep" => "Setup.each", "send(:alias_method, :map, :keep)" => "Setup.map", "def run = yield\n alias run keep" => "run",
      "send(:define_method, :capture) { |&b| @block = b }" => "capture", "%i[capture tag].each { |n| define_method(n) { |&b| @block = b } }" => "capture", "NAMES.each { |n| alias_method n, :keep }" => "capture",
      "'capture tag'.split.each { |n| alias_method n, :keep }" => "capture", "def capture = yield\n FOUND.names.each { |n| alias_method n, :keep }" => "capture", "Enumerable.instance_methods.each { |n| define_method(n) { |&b| @block = b } }" => "Setup.map",
      "%w[capture].each { |n| class_eval(\"def \#{n}(&b) = @block = b\") }" => "capture", "delegate :map, to: :store" => "Setup.map", "delegate :by, to: :store, prefix: :index" => "Setup.index_by"
    }.each { |store, call| refute controller("", texts: use.merge("c.rb" => kept[store, call], "d.rb" => "NAMES = %w[capture].freeze\n")), store }
    ["NAMES.each { |n| alias_method n, :keep }", "alias other keep", "delegate :name, to: :store", "attr_accessor :block", "FOUND.names.each { |n| alias_method n, :keep }"].each { |store| assert controller("", texts: use.merge("c.rb" => kept[store, "capture"], "d.rb" => "NAMES = %w[tag].freeze\n")), store }
  end

  # A def hands its block to nothing else only where each use of it is one
  # that is known to run it.
  def test_a_def_that_uses_its_block_in_another_way_may_keep_it
    use = { "b.rake" => "a = @shops.show\n" }
    text = ->(body) { "class Setup\n def self.keep(&b)\n #{body}\n end\n keep { Shop.go(self) }\nend\n" }
    ["eval(\"@block = b\")", "@block = (b ||= 1)", "@block = (b &&= b)", "@block = (b >>= to_proc)", "b = b\n b.call", "@block = b.itself", "c = b\n @block = c", "b.call(b)", "if b then @block = b end"].each { |body| refute controller("", texts: use.merge("c.rb" => text[body])), body }
    ["b.call", "b.call if b", "yield if block_given?", "return unless b\n b.call(1)", "[1].each(&b)"].each { |body| assert controller("", texts: use.merge("c.rb" => text[body])), body }
    refute controller("", texts: use.merge("c.rb" => "class Setup\n KEPT = Hash.new { Shop.go(self) }\nend\n"))
  end

  # A module that no text names, given to what is no controller, takes nothing
  # away, though a module of the app's hands self on.
  def test_a_module_given_to_what_is_no_controller
    hand = "module Watched\n def go = keep(self)\nend\n"
    use = { "b.rake" => "a = @shops.show\n" }
    ["class Shop\n include made(1)\nend", "class Shop\n class << self\n  include made(1)\n end\nend", "made = Module.new { extend ActiveSupport::Concern }", "ActiveSupport.on_load(:active_record_sqlite3adapter) { prepend made }", "describe { it { expect(page).to include(shop) } }", "RSpec.configure { |config| config.include Other, type: :request }", "ActiveSupport.run_load_hooks(:shop, 1)\nActiveSupport.on_load(:active_record) { include made }",
     "it { expect(page).not_to match(1).and(include(shop)) }"].each { |text| assert controller("", texts: use.merge("c.rb" => hand + text)), text }
    ["include made(1)", "it { include(shop) }", "it { page.to include(shop) }", "def expect(a) = self\nit { expect(page).to include(shop) }", "it { expect(page).to satisfy { include(shop) } }", "ActiveSupport.on_load(:action_controller) { prepend made }", "class ShopsController\n include made(1)\nend",
     "module Other\n include made(1)\nend", "ActiveSupport.run_load_hooks(name, 1)\nActiveSupport.on_load(:active_record) { include made }"].each { |text| refute controller("", texts: use.merge("c.rb" => hand + text)), text }
  end

  # The booted app settles which names are its own, and which module is on
  # which class.
  def test_a_class_that_the_booted_app_does_not_hold_may_be_another
    use = { "b.rake" => "a = @shops.show\n" }
    owned = ->(name) { { "::ShopsController" => "class", "::Shop" => "class", "::Watched" => "module" }[name] }
    { "class Shop" => true, "class Desk" => false, "class Desk < Shop" => true, "class Desk < ActionController::Base" => false, "module Other" => false, "module Watched" => true, "class Object" => false }.each do |head, void|
      assert_equal void, controller("", texts: use.merge("c.rb" => "#{head}\n def go = keep(self)\nend"), owned: owned), head
    end
    late = use.merge("c.rb" => "module Watched\n def go = keep(self)\nend\nclass ShopsController\n include Watched\nend")
    [true, false].each { |shown| assert_equal shown, controller("", texts: late, owned: owned, mixed: ->(_, _) { shown }) }
  end

  def test_a_symbol_of_an_action_reads_it_only_where_a_call_takes_it_for_a_method
    ["def go = log(kind: :show)", "KINDS = %i[show edit].freeze", "def go = kind == :show", "def go = \"show\"", "def go\n case kind when :show then 1 end\nend", "def go = visit([:show, 1])", "caches_page :show", "def self.caches_page(*) = super\n caches_page :show", "skip_before_action :go, only: :show", "private :show"]
      .each { assert controller(_1), _1 }
    [
      "def go = send(:show)", "def go = page.public_send(\"show\", 1)", "def go = pages.map(&:show)", "def go = method(:show)", "alias other show", "alias_method :other, :show",
      "helper_method :show", "delegate :show, to: :page", "before_action :go, if: :show", "keep :go, unless: [:show]", "layout :show",
      "WHEN = { if: :show }.freeze", "def self.kept(base) = base.after_action(:go, unless: :show)", "rate_limit by: :show", "delegate_missing_to :show", "watch :show",
      "def self.caches_page(*names) = names.each { after_action { send(_1) } }\n caches_page :show", "def go = :show.to_proc.call(self)", "def go = to_enum(:show)",
      "NAMES = %i[show].freeze\n def go = NAMES.each { public_send(_1) }", "def go = keep(:show)\n def keep(name) = page.send(name)"
    ].each { refute controller(_1), _1 }
    assert controller("", texts: { "b.rb" => "class Client\n  KIND = :show\n  def go = ask(:show)\nend\nget :show\n" })
    assert controller("", texts: { "b.rb" => "class Client\n  validates :name, if: :show\nend\n" }), "a condition of another class"
    assert controller("", texts: { "b.rb" => "class Client\n  KIND = :show\n  def go = send(KIND)\n  def [](name) = page.send(name)\nend\nclass Other\n def go = {}[:show]\nend\n" }), "a send on another class's self"
    refute controller("", texts: { "b.rb" => "ShopsController.after_action :go, if: :show\n" })
    forwards = ->(body) { { "b.rb" => "class Held\n#{body}\nend\nclass Other\n  def go = Held.show.to_s\nend\n" } }
    assert controller("", texts: forwards.call("def method_missing(name) = 1"))
    ["def self.method_missing(name) = page.send(name)", "class << self\n  delegate_missing_to :page\nend"].each { |body| refute controller("", texts: forwards.call(body)), body }
    refute controller("", texts: { "b.rb" => "class Client\n  def go(pages) = pages.each(&:show)\nend\n" })
    refute record("def go\n run\n 1\nend\nKINDS = %i[run]"), "a method that is no action keeps the strict reading"
  end

  # Active Record runs these as statements (ActiveRecord::Migration#exec_migration).
  def test_a_migration_needs_no_caller
    moved = ->(body, **options) { dropped("class AddShops\n  def change = tick\n#{body}\nend\n", "change", owner: "::AddShops", action: true, through: V::RUNS_MIGRATION, **options) == ["change"] }
    assert moved.call("")
    assert moved.call("", texts: { "b_spec.rb" => "it { expect { go }.to change { Shop.count } }\n" })
    refute moved.call("def go = change.to_s")
    refute moved.call("def exec_migration(...)\n a = super\n a.to_s\nend")
    refute moved.call("def go = send(:change)")
    refute moved.call("def exec_migration(_, way) = keep(public_send(way))")
    refute moved.call("def revert(*) = super { keep(yield) }.to_s")
    refute moved.call("def revert(*) = keep(yield)")
    assert moved.call("def exec_migration(...) = super")
    assert moved.call("", texts: { "b.rb" => "class Shop\n  def revert = keep(1)\nend\n" })
  end

  def test_an_action_is_read_by_what_runs_around_it
    show = ->(body) { controller(body, arounds: ["wrap"]) }
    assert show.("def wrap\n yield\nend")
    assert show.("def wrap\n yield\n 1\nend")
    refute show.("def wrap\n a = yield\n 1\nend")
    refute show.("def wrap(&block)\n block.call\nend")
    refute controller("", arounds: ["gem_wrap"]), "a def that no text shows"
    assert controller("def process_action(...)\n super\nend")
    refute controller("def process_action(...)\n a = super\n 1\nend")
  end

  # The queue runs perform and drops what it gives, so a job needs no
  # caller, and perform_now of one job says nothing of another.
  def test_what_the_queue_runs_of_a_job_is_dropped
    job = lambda do |body, inside = "", texts: {}|
      dropped("class ShopJob\n  def perform = tick\n#{inside}\nend\n#{body}\n", "perform", owner: "::ShopJob", action: true, through: V::RUNS_JOB,
        classes: %w[ShopJob Shop::OtherJob], texts:) == ["perform"]
    end
    [
      "", "def go = ShopJob.perform_later(1)", "def go\n ShopJob.perform_now(1)\n 1\nend", "class Go\n def go = OtherJob.perform_now(1).to_s\nend",
      "def go = shop.save(kind: :perform)", "class GoTest\n def go\n assert_difference(\"1\") { ShopJob.perform_now }\n 1\n end\nend", "2.times { ShopJob.perform_now }",
      "def go\n ActiveRecord::Base.transaction { ShopJob.perform_now }\n 1\nend"
    ].each { assert job.(_1), _1 }
    [
      "def go\n a = ShopJob.perform_now(1)\n 1\nend", "def go = UnknownJob.perform_now(1).to_s", "def go = [ShopJob, 1].first.perform_now.to_s", "def go = ShopJob.new.perform.to_s",
      "def go = ActiveJob::Base.execute(data).to_s", "def go = jobs.map(&:perform_now)", "def go = ShopJob.public_send(:perform_now).to_s", "def go = ShopJob.method(:perform_now).call.to_s",
      "def go = list.map { ShopJob.perform_now }", "def go = store.transaction { ShopJob.perform_now }.to_s",
      "class GoTest\n def go = assert_equal(1, assert_nothing_raised { ShopJob.perform_now })\nend",
      "class GoTest\n def assert_difference(_) = say(yield)\n def go\n assert_difference(\"1\") { ShopJob.perform_now }\n 1\n end\nend",
      "class Integer\n def times = say(yield)\nend\n2.times { ShopJob.perform_now }"
    ].each { refute job.(_1), _1 }
    ["around_perform { |job, block| tick\n block.call }", "around_perform do |_, block|\n block.call\n 1\n end", "around_perform do |_, block|\n ActiveRecord::Base.uncached { block.call }\n end",
     "def perform_now = super"].each { assert job.("", _1), _1 }
    ["around_perform { |job, block| say(block.call) }", "around_perform { |job, block| run(&block) }", "around_perform { |job, block| a = block\n a.call }", "around_perform { |job, block| 1.then { |block| block.call } }",
     "around_perform { |job, *rest| rest.first.call }", "around_perform { |job, block| say(binding)\n block.call }", "around_perform(&WRAP)", "around_perform :timed",
     "def perform_now = say(super)", "def _perform_job = 1", "def rescue_it = say(perform)", "def self.go = new.perform_now.to_s", "set_callback(:perform, :around) { |_, block| say(block.call) }",
     "set_callback :perform, :around, :timed", "def again = say(run_callbacks(:perform) { perform })"].each { refute job.("", _1), _1 }
  end

  # A value with no type, a class it does not name, and a job with options
  # may run any job, and what stands around a run can be set from any text.
  def test_a_place_that_may_run_any_job_reads_each_one
    job = lambda do |body, type = nil, beside = ""|
      dropped("class ShopJob\n  def perform = tick\nend\n#{body}\n", "perform", owner: "::ShopJob", action: true, through: V::RUNS_JOB, classes: %w[ShopJob], texts: { "b.rb" => beside },
        types: type ? { ["a.rb", 5, "perform_now"] => [type], ["a.rb", 5, "perform"] => [type] } : {}) == ["perform"]
    end
    ["untyped", "::Class", "::ActiveJob::ConfiguredJob", "::Object", nil].each do |type|
      refute job.("def go = kind.perform_now(1).to_s", type), type
      assert job.("def go\n kind.perform_now(1)\n 1\nend", type), type
    end
    refute job.("def go = kind.perform.to_s", "untyped")
    refute job.("def go = ShopJob.set(queue: :low).perform_now(1).to_s")
    ["class Boot\n def self.start = ActiveJob::Base.around_perform { |job, block| say(block.call) }\nend", "module Timing\n def self.on(kind) = kind.around_perform { |job, block| say(block.call) }\nend",
     "ActiveJob::Callbacks.set_callback(:execute, :around) { |_, block| say(block.call) }", "module Boot\n ActiveJob::Base.prepend(Module.new { def perform_now = say(super) })\nend",
     "module Loud\n def execute(data) = say(super)\nend", "Boot = -> { define_method(:perform) { say(super()) } }"].each { refute job.(_1), _1 }
    assert job.("class Order\n def execute(data) = say(data)\nend")
    assert job.("", nil, "class Order\n set_callback(:save, :around) { |_, block| say(block.call) }\nend")
  end

  # Action Cable runs the public methods of a channel by their name and
  # drops what they give, and so do its callbacks.
  def test_what_action_cable_runs_of_a_channel_is_dropped
    channel = lambda do |body, inside = "", name = "present", **others|
      dropped("class ShopChannel\n  def #{name} = tick\n#{inside}\nend\n#{body}\n", name, owner: "::ShopChannel", action: true, through: V::RUNS_CHANNEL, **others) == [name]
    end
    ["", "class GoTest\n def go\n perform :present\n 1\n end\nend", "class GoTest\n def go = say(perform(:absent))\nend", "def go = job.perform(1).to_s"].each { assert channel.(_1), _1 }
    assert channel.("", "", words: ["this.perform(\"present\")"])
    assert channel.("", "on_subscribe :present, unless: :subscription_rejected?")
    ["class GoTest\n def go = say(perform(:present))\nend", "class GoTest\n def go = say(perform(name))\nend", "def go = subscription.perform_action(\"action\" => \"present\").to_s",
     "def go = subscription.public_send(:perform_action, data).to_s", "def go = subscription.present.to_s"].each { refute channel.(_1), _1 }
    ["def absent = say(present)", "on_subscribe :absent, if: :present", "def perform_action(data) = say(super)", "def dispatch_action(action, data) = 1", "def absent(name) = say(send(name, :present))"].each { refute channel.("", _1), _1 }
    ["class Go\n def go(link) = say(link.subscriptions.execute_command(data))\nend", "class Go\n def go(link) = say(link.handle_channel_command(data))\nend", "class Link\n around_command :timed\nend",
     "module Loud\n def perform_action(data) = say(super)\nend", "ActionCable::Channel::Base.set_callback(:subscribe, :around) { |_, block| say(block.call) }",
     "def go(channel) = channel.define_singleton_method(:present) { super().to_s }"].each { refute channel.(_1), _1 }
    assert channel.("class GoTest\n def go\n unsubscribe\n 1\n end\nend", "", "unsubscribed")
    refute channel.("class GoTest\n def go = say(unsubscribe)\nend", "", "unsubscribed")
    refute channel.("def go = subscription.unsubscribe_from_channel.to_s", "", "unsubscribed")
  end

  def test_perform_now_gives_what_perform_gives
    job = ->(body) { dropped("class ShopJob\n  def perform = tick\nend\nclass Shop\n#{body}\nend\n", "perform", owner: "::ShopJob") == ["perform"] }
    assert job.("def go\n ShopJob.perform_now(1)\n 1\nend")
    refute job.("def go\n a = ShopJob.perform_now(1)\n 1\nend")
  end

  DROPS = ["if ready\n%s\nend", "unless ready\n1\nelse\n%s\nend", "begin\n%s\nrescue ArgumentError\n2\nend", "(%s)", "case kind\nwhen 1\n%s\nend", "begin\n%s\nend"].freeze
  READS = ["a = (%s)", "say((%s))", "list.map { %s }", "[(%s)]", "!(%s)", "@a ||= (%s)", "(%s).to_s"].freeze

  # However deep a call is written, one place around it that reads the value
  # is enough, and none leaves it dropped.
  def test_a_place_around_the_call_decides_at_any_depth
    Hegel.test do |tc|
      around = tc.draw(arrays(sampled_from(DROPS + READS), max_size: 5))
      body = around.reduce("run") { |inner, shape| shape.sub("%s") { inner } }
      assert_equal (around & READS).empty?, record("def go\n#{body}\n1\nend"), body
    end
  end
end
