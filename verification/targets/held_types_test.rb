# frozen_string_literal: true

require "json"
require "minitest/autorun"
require "open3"
require "rbconfig"
require "tmpdir"

# Runs the three scripts of held_types/ on an invented class with planted wrong types.
class HeldTypesTest < Minitest::Test
  TOOLS = File.expand_path("held_types", __dir__)
  APP = {
    "app/order.rb" => <<~RUBY,
      class Order
        attr_reader :note
        def initialize(note, count: 1)
          @note = note
          @count = count
        end
        def count = @count
        def label = "x"
        def tags = [:a, 1]
        def none = []
        def find(id) = (id > 1 ? self : nil)
        def boom = raise("no")
        def stop = raise("no")
        def safe
          boom
        rescue RuntimeError
          nil
        end
        def pay(gateway) = gateway.charge
        def never = 1
        def rows(*rows, **rest) = rows.size
        def self.make(note) = new(note)
        def pick(flag) = flag ? "s" : 1
        def wide = "a"
      end
    RUBY
    "sig/sigfactory/order.rbs" => <<~RBS,
      class Order
        @note: ::String
        @count: ::Integer
        def note: () -> ::String
        def initialize: (::String note, ?count: ::Integer) -> void
        def count: () -> ::String
        def label: () -> ::String
        def tags: () -> ::Array[::Symbol]
        def none: () -> ::Array[::Symbol]
        def find: (::Integer id) -> ::Order
        def boom: () -> ::Integer
        def stop: () -> bot
        def safe: () -> ::Integer
        def pay: (::_Needs_charge gateway) -> untyped
        def never: () -> ::Integer
        def rows: (*::Integer rows, **::String rest) -> ::Integer
        def self.make: (::String note) -> ::Order
        def pick: (true flag) -> ::String | (false flag) -> ::Integer
      end
      interface _Needs_charge
        def charge: () -> untyped
      end
    RBS
    "sig/hand/order.rbs" => "class Order\n  def wide: () -> (::String | ::Integer | nil)\nend\n",
    "test/order_test.rb" => <<~RUBY
      require "minitest/autorun"
      require_relative "../app/order"
      class OrderTest < Minitest::Test
        class FakePay; def charge = 1; end
        def test_all
          order = Order.make("n")
          %i[count label tags none safe wide].each { order.public_send(_1) }
          [1, 2].each { order.find(_1) }
          [true, false].each { order.pick(_1) }
          order.rows(1, :b, k: "v")
          order.pay(FakePay.new)
          assert_raises(NoMethodError) { order.pay(1) }
          assert_raises(RuntimeError) { order.stop }
          Order.make(FakePay.new)
        end
      end
    RUBY
  }.freeze

  def run!(env, *command, chdir:)
    out, status = Open3.capture2e(env, RbConfig.ruby, *command, chdir: chdir)
    assert status.success?, out
    out
  end

  # Each place with what the report says of it.
  def places(spoil: false)
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      APP.each { |path, text| FileUtils.mkdir_p(File.dirname("#{root}/#{path}")) && File.write("#{root}/#{path}", text) }
      run!(spoil ? { "HELD_SPOIL" => "1" } : {}, "#{TOOLS}/plan.rb", root, "#{root}/plan.json", chdir: Dir.pwd)
      run!({ "HELD_PLAN" => "#{root}/plan.json", "HELD_OUT" => "#{root}/tally" }, "-r#{TOOLS}/watch.rb", "test/order_test.rb", chdir: root)
      @totals = run!({}, "#{TOOLS}/report.rb", "#{root}/plan.json", "#{root}/tally", "--places", "#{root}/places.tsv", chdir: root)
      File.readlines("#{root}/places.tsv", chomp: true).to_h { |line| (said, by, _, id, _, _, never) = line.split("\t"); [id, [said, by, never.to_s]] }
    end
  end

  def test_a_wrong_type_breaks_and_a_true_one_holds
    said = places.transform_values(&:first)

    assert_equal ["parameter Order#pay place:0", "parameter Order#rows rest:0", "result Order#count", "result Order#find",
                  "result Order#safe", "result Order#tags"], said.select { _2 == "broke" }.keys.sort
    assert_equal ["parameter Order#initialize place:0", "parameter Order.make place:0", "result Order#note", "variable Order @note"],
                 said.select { _2 == "fake" }.keys.sort
    assert_equal({ "result Order#never" => "unreached", "result Order#boom" => "open", "result Order#none" => "partly" },
                 said.slice("result Order#never", "result Order#boom", "result Order#none"))
    # The overload that a call fits says which result may come, and a raise is what `bot` says.
    assert_equal %w[held held held], said.values_at("result Order#pick", "result Order#stop", "result Order.make")
    assert_match(/^tests run: 1; .* trouble: 0$/, @totals)
    refute_match(/Order/, @totals, "the totals name code")
  end

  def test_a_hand_written_type_is_apart_and_its_unseen_members_are_named
    assert_equal ["held", "hand", "::Integer nil"], places.fetch("result Order#wide")
  end

  def test_with_every_type_wrong_each_place_a_value_settles_breaks
    kept = places(spoil: true).select { |_, (said, *)| %w[held partly].include?(said) }
    assert_empty kept
  end
end
