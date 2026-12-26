# frozen_string_literal: true

require "test_helper"
require "sigfactory/needs"
require "sigfactory/plain_hashes"

# Whether a read of a hash asks its key for what every object answers alone.
class PlainHashesTest < Minitest::Test
  def reads?(call, texts, replaced: [])
    node = Prism.parse(call).value.statements.body.first
    Sigfactory::PlainHashes.new({ "a.rb" => texts }, ->(name) { replaced.include?(name) }).reads?(node)
  end

  HELD = "class Cart\n  RATES = { \"a\" => 1 }.freeze\n  BY_NAME = %w[a b].index_by(&:to_s)\n  ALL = [1, 2].freeze\n  INDEX = ALL.group_by(&:to_s).freeze\nend\n"

  def test_a_key_that_is_looked_up
    ["RATES[key]", "Cart::RATES[key]", "RATES.fetch(key, 1)", "RATES.key?(key)", "BY_NAME[key]", "Cart::INDEX[key]", "{ a: 1 }[key]", "(RATES)[key]", "RATES.dig(key)"].each { |call| assert reads?(call, HELD), call }
    # A block gets the key, the second name of dig goes to what was found, and
    # nothing is known of the others.
    ["RATES.fetch(key)", "RATES.fetch(key) { _1.size }", "RATES.dig(key, 1)", "RATES.delete(key)", "OTHER[key]", "rates[key]", "@rates[key]", "RATES.to_a[key]", "RATES[key, 1]", "Money::RATES[key]"].each { |call| refute reads?(call, HELD), call }
  end

  # A hash with a block of its own hands it the key.
  def test_a_constant_that_may_hold_another_hash
    [
      "RATES = Hash.new { |hash, key| hash[key] = key.size }", "RATES = load", "RATES = { **more }", "RATES ||= {}", "RATES, B = {}, 1", "class RATES\nend", "Cart::RATES = load",
      "Cart.const_set(:RATES, load)", "Cart.const_set(name, load)", "Cart::RATES.default_proc = proc { _2.size }", "RATES = { a: 1 }.merge(more)", "RATES = books.index_by(&:id)"
    ].each { |text| refute reads?("RATES[key]", "#{HELD}#{text}\n"), text }
    assert reads?("RATES[key]", "#{HELD}class Other\n  RATES = {}\nend\nRATES == 1\n")
  end

  # `replace` gives a hash the block of another one, so one that is not frozen
  # has to stay with the lines that the texts show.
  def test_a_constant_that_a_text_hands_on
    open = "RATES = { \"a\" => 1 }\n"
    ["RATES.replace(more)", "fill(RATES)", "all = RATES", "def rates = RATES", "def rates = RATES.clear", "[RATES]", "RATES.tap { _1 }", "RATES.any?(&check)", "RATES.send(:replace, more)", "Cart::RATES.replace(more)", "go { RATES }"].each do |text|
      refute reads?("RATES[key]", "#{open}#{text}\n"), text
      assert reads?("RATES[key]", "#{open.chomp}.freeze\n#{text}\n"), text
    end
    ["RATES[:b] = 2", "RATES[:b] ||= 2", "def drop\n  RATES.clear\n  1\nend", "RATES.keys.each { go(_1) }", "RATES.each_key { go(_1) }\n1", "if RATES.any?\n  1\nend"].each { |text| assert reads?("RATES[key]", "#{open}#{text}\n"), text }
  end

  def test_an_instance_variable_that_a_text_hands_on
    ["@rates.replace(all)", "keep(@rates)", "@rates", "@rates.clear", "@rates = {}", "return @rates", "all = @rates", "@rates.merge!(all)", "@rates.instance_eval { all }"].each { |line| refute reads_in?(KEPT.sub("\nend\n", "\n  def fill(all) = (#{line})\nend\n")), line }
    ["@rates[:a] = all", "@rates.size", "@rates.delete(:a)", "@rates.each_value { all }; 1", "@rates = {}; 1"].each { |line| assert reads_in?(KEPT.sub("\nend\n", "\n  def fill(all) = (#{line})\nend\n")), line }
  end

  # Whether each write of an element keeps its key where no line gives one back.
  def keeps?(text, listed: [], replaced: [])
    hashes = Sigfactory::PlainHashes.new({ "a.rb" => text }, ->(name) { replaced.include?(name) }, listed: ->(name) { listed.include?(name) })
    queue = [Prism.parse(text).value]
    found = []
    while (node = queue.pop)
      key = node.respond_to?(:arguments) && node.respond_to?(:receiver) && node.receiver && node.arguments&.arguments&.first
      found << hashes.keeps?(node) if key && key.slice == "key" && !(node.is_a?(Prism::CallNode) && node.name == :[])
      queue.concat(node.compact_child_nodes)
    end
    refute_empty found, text
    found.all?
  end

  def test_a_key_that_a_hash_keeps
    kept = ->(line, more = "1") { "class Cart\n  def initialize = @rates = {}\n  def rate(key) = (#{line})\n  def more(all) = (#{more}; 1)\nend\n" }
    lines = ["@rates[key] = 1", "@rates[key] ||= 1", "@rates[key] &&= 1", "@rates[key] += 1"]
    lines.each { |line| assert keeps?(kept.(line)), line }
    # Each of these gives a key to other code, or may.
    ["@rates.keys", "@rates.each { |k, _| all << k }", "@rates.each_key { all << _1 }", "@rates.each_pair { |pair| all << pair }", "@rates.shift", "@rates.any? { |k, _| k.size }", "@rates.count { |k, _| k.size }", "all.push(@rates)"].each do |more|
      refute keeps?(kept.("@rates[key] ||= 1", more)), more
    end
    ["@rates.size", "@rates.each_value { all << _1 }", "@rates.values", "@rates.key?(1)", "@rates.delete(2)", "@rates.any?"].each { |more| assert keeps?(kept.("@rates[key] ||= 1", more)), more }
    refute keeps?(kept.("@rates[key, 2] = 1"))
    refute keeps?(kept.("all[key] = 1"))
    refute keeps?(kept.("@rates.store(key, 1)"))
    refute keeps?(kept.("@rates[key] ||= 1"), listed: [:[]=])
    refute keeps?(kept.("@rates[key] ||= 1"), replaced: [:hash])
    # A class of the app with a [] of its own says nothing of a hash.
    assert keeps?(kept.("@rates[key] ||= 1"), replaced: %i[[] []=])
  end

  # The hash of a variable that another line may name in its own way gives
  # its keys to that line.
  def test_a_key_that_code_outside_of_the_class_may_get
    kept = "class Cart\n  def initialize = @rates = {}\n  def rate(key) = (@rates[key] ||= 1)\n  LINE\nend\n"
    ["attr_reader :rates", "attr_reader(*NAMES)", "delegate :each_key, to: :@rates", "def_delegators \"@rates\", :keys", "def told = instance_values", "def told = instance_variables.first",
     "def told(name) = instance_variable_get(name)", "def told = instance_variable_get(:@rates)", "def told = eval(\"@rates\")", "def told(code) = eval(code)", "def told = send(:binding)",
     "def told(one) = @rates.any?(one)", "def told(one) = @rates.count(one)"].each do |line|
      refute keeps?(kept.sub("LINE", line)), line
      refute keeps?("#{kept.sub("LINE", "")}class Page\n  #{line}\nend\n"), line unless line.include?("(one)")
    end
    ["attr_reader :other", "delegate :size, to: :@other", "def told = eval(\"1\")", "def told = instance_variable_get(:@other)", "def told = instance_eval { 1 }", "def told = \"a@b.c\""].each { |line| assert keeps?(kept.sub("LINE", line)), line }
  end

  def test_a_constant_that_keeps_a_key
    assert keeps?("RATES = {}\ndef rate(key) = RATES[key] ||= 1\n")
    refute keeps?("RATES = {}\ndef rate(key) = RATES[key] ||= 1\ndef all(list) = RATES.each_key { list << _1 }\n")
    refute keeps?("RATES = {}\ndef rate(key) = RATES[key] ||= 1\ndef all = RATES\n")
  end

  # Whether the read is one inside a class, which `KEY` stands for, with the other texts beside it.
  def reads_in?(text, others = "", replaced: [], held: Set.new)
    tree = Prism.parse(text).value
    queue = [tree]
    call = nil
    while (node = queue.pop)
      call = node if node.is_a?(Prism::CallNode) && node.arguments&.arguments&.first&.slice == "key" && node.receiver
      queue.concat(node.compact_child_nodes)
    end
    Sigfactory::PlainHashes.new({ "a.rb" => text, "b.rb" => others }, ->(name) { replaced.include?(name) }, held: -> { held }).reads?(call)
  end

  KEPT = "class Cart\n  def initialize = @rates = {}\n  def rate(key) = @rates[key]\nend\n"

  def test_an_instance_variable_that_every_line_of_its_class_writes_as_one
    assert reads_in?(KEPT)
    ["@rates ||= {}", "@rates = Hash.new(0)", "@rates = books.index_by(&:id)"].each { |line| assert reads_in?(KEPT.sub("@rates = {}", line)), line }
    ["@rates = books", "@rates = Hash.new { |hash, it| hash[it] = it.size }", "@rates, @b = {}, 1", "@rates &&= {}", "@other = {}"].each { |line| refute reads_in?(KEPT.sub("= @rates = {}", "= (#{line})")), line }
    refute reads_in?(KEPT.sub("{}", "books.index_by(&:id)"), replaced: [:index_by])
    [nil, Set["@rates"]].each { |held| refute reads_in?(KEPT, held:) }
  end

  def test_an_instance_variable_that_other_code_may_write
    [
      "class Cart\n  def fill(all) = @rates = all\nend", "class Cart < Library\nend", "class Cart\n  include Library\nend", "class Cart\n  attr_accessor :rates\nend", "class Cart\n  attr_writer(*names)\nend", "Cart.include(Library)",
      "class Box < Cart\nend", "module Own\n  def fill(all) = @rates = all\nend", "class Box < Other::Base\n  def fill(all) = @rates = all\nend", "Cart.class_eval { def fill(all) = @rates = all }",
      "module Own\n  attr_writer(*names)\nend", "module Own\n  attr_writer :rates\nend", "cart.instance_variable_get(:@rates).default_proc = proc { _2.size }",
      "class Box\n  def cart.fill(all) = @rates = all\nend", "class Box\n  def Cart.fill(all) = @rates = all\nend", "class Box\n  class << cart\n    def fill(all) = @rates = all\n  end\nend",
      "Low = Class.new(Cart)\nclass Low\n  def fill(all) = @rates = all\nend"
    ].each { |text| refute reads_in?(KEPT, text), text }
    ["class Box\n  def fill(all) = @rates = all\nend", "class Box < Library\n  attr_accessor(*names)\nend\nclass Library\nend"].each { |text| assert reads_in?(KEPT, text), text }
    # A read in a module is one of the objects that take the module.
    refute reads_in?("module Own\n  def initialize = @rates = {}\n  def rate(key) = @rates[key]\nend\n")
  end

  # A BasicObject has no hash, so the parameter is written as one that has.
  def test_what_a_key_is_asked_for
    needs = Sigfactory::Needs.new({ "q.rb" => "class Q\n  def rate(key, other) = RATES[key] + OTHERS[other]\nend\n" }, ->(_, _) { [] }, looks: ->(call) { call.receiver&.slice == "RATES" })
    assert_equal ["hash"], needs.some("::Q#rate", 0).to_h.values.flat_map(&:to_a).uniq
    assert_empty needs.some("::Q#rate", 1).to_h.values.flat_map(&:to_a)
  end

  # `def [](id)` of a class of the app stands in front of no hash.
  def test_a_name_that_only_a_class_of_the_app_has
    apart = lambda do |call, listed, replaced|
      node = Prism.parse(call).value.statements.body.first
      Sigfactory::PlainHashes.new({ "a.rb" => HELD }, ->(name) { replaced.include?(name) }, listed: ->(name) { listed.include?(name) }).reads?(node)
    end
    assert apart.("RATES[key]", [], %i[[] freeze new])
    refute apart.("RATES[key]", [:[]], [])
    refute apart.("RATES[key]", [:freeze], [])
    refute apart.("RATES[key]", [], [:hash])
  end

  def test_a_name_that_the_app_gives_a_method_of_its_own
    refute reads?("RATES[key]", HELD, replaced: [:[]])
    refute reads?("RATES[key]", HELD, replaced: [:freeze])
    refute reads?("BY_NAME[key]", HELD, replaced: [:index_by])
  end
end
