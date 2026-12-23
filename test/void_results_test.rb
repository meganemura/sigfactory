# frozen_string_literal: true

require "test_helper"
require "sigfactory/void_results"
require "hegel"

# Which methods have a value that no code reads, as Workspace asks it.
class VoidResultsTest < Minitest::Test
  include Hegel::Syntax::Methods
  V = Sigfactory::VoidResults
  HOLDS = {
    "::Shop" => [V::RECORD], "::ShopsController" => [V::ACTION], "::Found" => [V::ACTION], "::ShopJob" => [V::JOB]
  }.freeze

  # The names of the methods of the owner that are void, of those asked.
  def dropped(text, *names, owner: "::Shop", action: false, arounds: [], related: nil, hidden: false, **others)
    line = 0
    asked = names.map { |name| V::Asked.new(owner: owner, name: name, singleton: false, places: [["a.rb", text.lines.index { _1.match?(/def #{Regexp.escape(name)}(?!\w)/) }.to_i + 1]], hidden: hidden, action: action, arounds: arounds) }
    reader = V.new({ "a.rb" => text }.merge(others.fetch(:texts, {})), others.fetch(:pages, {}), others.fetch(:words, []), ->(name, above) { HOLDS.fetch(name, []).include?(above) }, others.fetch(:types, {}))
    reader.dropped(asked, related || ->(one, other) { one == other && HOLDS.key?(one) }).map(&:name)
  end

  def record(body, **options) = dropped("class Shop\n  def run = tick\n#{body}\nend\n", "run", **options) == ["run"]

  def controller(body, **options) = dropped("class ShopsController\n  def show = tick\n#{body}\nend\n", "show", owner: "::ShopsController", action: true, **options) == ["show"]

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

  def test_a_name_that_something_may_run_reads_it
    [
      "def go\n method(:run)\n 1\nend", "def go\n send(\"run\")\n 1\nend", "def go\n list.map(&:run)\n 1\nend", "def go\n shop.send(\"\#{a}un\")\n run\n 1\nend",
      "def go\n send(name).to_s\n run\n 1\nend", "delegate :run, to: :shop", "alias_method :other, :run", "def go\n instance_eval(\"a = run\")\n run\n 1\nend"
    ].each { refute record(_1), _1 }
    # A word of a text for people is no name.
    assert record("def go\n run\n create!(name: \"\#{a}_\#{b}n\", also: 1)\n create!({ name: \"\#{a}n\" })\n 1\nend")
    refute record("def go\n run\n keep(\"\#{a}n\")\n 1\nend\ndef keep(name) = shop.send(name).to_s")
    refute record("def go\n run\n names << \"\#{a}n\"\n 1\nend")
  end

  def test_a_computed_name_may_be_what_the_call_can_run
    go = "def go\n run\n 1\nend"
    refute record("#{go}\ndef ask(shop, name) = shop.public_send(name).to_s")
    # A private method, and arguments that the def does not take.
    assert record("#{go}\ndef ask(shop, name) = shop.public_send(name).to_s", hidden: true)
    refute record("#{go}\ndef ask(shop, name) = shop.send(name).to_s", hidden: true)
    assert record("#{go}\ndef ask(shop, name) = shop.send(name, 1).to_s", hidden: true)
    refute record("#{go}\ndef ask(shop, name, *all) = shop.send(name, *all).to_s")
    refute record("#{go}\ndef ask(shop, name, **all) = shop.send(name, **all).to_s")
    refute record("#{go}\ndef ask(shop, name) = shop.method(name).to_proc")
    refute record("#{go}\ndef ask(shop, text) = shop.instance_eval(text)")
  end

  def test_a_parameter_that_every_caller_spells_is_no_computed_name
    ask = "def go\n run\n 1\nend\ndef ask(shop, name) = shop.send(name).to_s\n"
    assert record("#{ask}def one = ask(shop, :title)")
    [
      "", "def one = ask(shop, :run)", "def one = ask(shop, :title)\ndef two = ask(shop, params[:a])", "def one = ask(shop, :title)\ndef two = ask(*all)",
      "def one = ask(shop, :title)\ndef two = method(:ask)", "def one = ask(shop, :title)\ndef two(name) = send(name, shop, :x)",
      "def one = ask(shop, :title)\ndef two = send(\"\#{a}sk\", shop, 1)"
    ].each { refute record("#{ask}#{_1}"), _1 }
    refute record("#{ask}def one = ask(shop, :title)", words: ["<% ask(shop, name) %>"])
    refute record("def go\n run\n 1\nend\ndef ask(shop, name)\n name = name.succ\n shop.send(name).to_s\nend\ndef one = ask(shop, :title)")

    keyed = "def go\n run\n 1\nend\ndef ask(shop, by:) = shop.send(by).to_s\n"
    assert record("#{keyed}def one = ask(shop, by: :title)")
    refute record("#{keyed}def one = ask(shop, by: :run)")
    refute record("#{keyed}def one = ask(shop, **all)")

    made = "def go\n run\n 1\nend\ndef self.ask(name)\n class_eval \"def \#{name}_text = \#{name}.to_s\"\nend\n"
    assert record("#{made}ask :title")
    refute record("#{made}ask :run")
    refute record("#{made}ask kind")
  end

  def test_a_value_that_leaves_by_another_way_is_read
    refute record("def go\n list.each { return run }\n 1\nend")
    refute record("def go\n -> { return run }\n 1\nend")
    refute record("def go\n run\n send(\"r\" + rest)\n 1\nend")
    # Two defs on a line cannot be told apart.
    refute record("def go; run; 1; end; def other = run")
    # A string of two pieces is one string, and a mark ends a name.
    assert record("def go\n run\n say \"a b \" \"\#{a}n\"\n 1\nend\ndef say(text) = text")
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

  def test_an_action_needs_no_caller_and_is_read_on_the_controller_alone
    assert controller("")
    assert controller("before_action :go, only: :show\n rate_limit to: 1, only: %i[show]\n after_action(only: [:show]) { 1 }\ndef go = tick")
    assert controller("def go\n render :show\n 1\nend\ndef gone\n redirect_to action: :show\nend")
    other = "def go\n other.show.to_s\n 1\nend"
    refute controller(other), "it may be the controller"
    assert controller(other.sub("show", "show(1)")), "an action takes no argument"
    { ["::Order"] => true, ["(::Order | nil)", "singleton(::ShopsController)"] => true, ["::Array[untyped]"] => true, ["untyped"] => false, ["::ShopsController"] => false,
      ["::Object"] => false, ["::_Shown"] => false, ["(::Order & ::Shown)"] => false }.each do |types, kept|
      assert_equal kept, controller(other, types: { ["a.rb", 4, "show"] => types }), types.inspect
    end
    refute controller("def go\n a = show\n 1\nend")
    refute controller("def go = show")
    refute controller("def go\n a = send(name)\n 1\nend")
    refute controller("caches_page :show")
    refute controller("", texts: { "b.rb" => "module Help\n  def go = controller.show\nend\n" })
    refute controller("", texts: { "b.rb" => "class Below < ShopsController\n  def show\n    a = super\n  end\nend\n" })
    assert controller("", texts: { "b.rb" => "class Below < ShopsController\n  def show\n    super\n    1\n  end\nend\n" })
    assert controller("", texts: { "b.rb" => "class Other\n  def go\n    a = show\n  end\nend\n" })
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
