# frozen_string_literal: true

require "test_helper"
require "sigfactory/refusals/saved_records"

# The columns of a record that a line has saved. Each line of HOLDS gives no
# nil, and each of REFUSED may, or stands for a mistake.
class SavedRecordsTest < Minitest::Test
  def test_a_save_does_not_carry_over_to_another_definition_or_call
    program = Prism.parse(<<~'RUBY').value
      class Labels
        def made = Customer.create!(name: "a")
        def ambiguous = "a"
        ambiguous
        unknown
      end
    RUBY
    names = { create!: ["::Customer.create!"], ambiguous: ["::Labels#ambiguous"] }
    edits = Sigfactory::SavedRecords.handed(program, Set["::Customer"], ->(name) { name == "made" }) do |call|
      names.fetch(call.name, [])
    end
    assert_empty edits
  end

  def test_nested_saves_keep_the_outer_record
    source = <<~'RUBY'
      class Labels
        def made(name) = Customer.create!(name: name)
        def booked(customer) = Order.create!(note: customer.name)
        def example
          order = Order.create! attributes_of made "a"
          other = booked Customer.create! name: "b"
        end
      end
    RUBY
    call = Data.define(:line, :name, :reached)
    calls = [call.new(2, "create!", ["::Customer.create!"]), call.new(3, "create!", ["::Order.create!"]),
             call.new(5, "create!", ["::Order.create!"]), call.new(5, "made", ["::Labels#made"]),
             call.new(6, "booked", ["::Labels#booked"]), call.new(6, "create!", ["::Customer.create!"])]
    shapes = Sigfactory::LiteralShapes.new(source, calls, Sigfactory::FilteredReaders::NO_QUERIES,
                                          Set["::Order", "::Customer"], once: ->(_) { true })
    assert_equal <<~'RUBY', shapes.written.lines[4, 2].map(&:strip).join("\n") + "\n"
      order = (Order.create! attributes_of (made "a";::Customer.first!);::Order.first!)
      other = (booked (Customer.create! name: "b";::Customer.first!);::Order.first!)
    RUBY
  end

  HOLDS = <<~'RUBY'
    Order.create!(note: "a").created_at.to_date
    Order.create!(note: "a").then { |order| order.created_at.to_date }
    Order.create!(note: "a").tap { |order| puts order.created_at.to_date }.created_at.to_date
    Order.find_or_create_by!(note: "a").created_at.to_date
    Customer.first!.orders.create!(note: "a").created_at.to_date
    (order = Order.create!(note: "a"); order.created_at.to_date)
    (order = Order.new(note: "a"); order.save!; order.created_at.to_date)
    (order = Order.new(note: "a"); order.update!(note: "b"); order.save!; [1].map { order.created_at.to_date })
    (order = Order.new(note: "a"); order.save ? order.created_at.to_date : nil)
    (order = Order.new(note: "a"); if order.valid? && order.save then order.created_at.to_date else order.errors.size end)
    (order = Order.new(note: "a"); return unless order.save; order.created_at.to_date)
    (order = Order.new(note: "a"); raise "no" if !order.save; order.created_at.to_date)
    (@order = Order.new(note: "a"); order = 1; if @order.save then puts(@order, order); @order.created_at.to_date end)
    (@order = Order.new(note: "a"); return unless @order.save; format("a"); @order.created_at.to_date)
    (@order = Order.new(note: "a"); if @order.save then Order.create(note: @order.remark); @order.created_at.to_date end)
    (@order = Order.new(note: "a"); if @order.save then @order.update(note: "b"); @order.created_at.to_date end)
  RUBY

  REFUSED = <<~'RUBY'
    Order.create!(note: "a").note.upcase
    Order.create!(note: "a").created_at.to_daet
    Order.create(note: "a").created_at.to_date
    Order.find_or_create_by(note: "a").created_at.to_date
    (order = Order.new(note: "a"); order.created_at.to_date)
    (order = Order.new(note: "a"); order.save; order.created_at.to_date)
    (order = Order.new(note: "a"); order.save!; order.created_at.to_daet)
    (order = Order.new(note: "a"); order.save!; order.note.upcase)
    (order = Order.new(note: "a"); order.save!; order = Order.new; order.created_at.to_date)
    (order = Order.new(note: "a"); order.save!; [Order.new].map { |order| order.created_at.to_date })
    (order = Order.new(note: "a"); unless order.save then order.created_at.to_date end)
    (order = Order.new(note: "a"); if order.save || order.valid? then order.created_at.to_date end)
    (order = Order.new(note: "a"); puts "no" unless order.save; order.created_at.to_date)
    (order = Order.new(note: "a"); order.save! if order.valid?; order.created_at.to_date)
    (@order = Order.new(note: "a"); @order.save!; @order.created_at.to_daet)
    (@order = Order.new(note: "a"); @order.save!; @order = Order.new; @order.created_at.to_date)
    (@order = Order.new(note: "a"); if @order.save then anew; @order.created_at.to_date end)
    (@order = Order.new(note: "a"); if @order.save then through; @order.created_at.to_date end)
    (@order = Order.new(note: "a"); if @order.save then send(:anew); @order.created_at.to_date end)
    (@order = Order.new(note: "a"); if @order.save then yield; @order.created_at.to_date end)
    (@order = Order.new(note: "a"); if @order.save then self.order, _ = Order.new, 1; @order.created_at.to_date end)
    (@order = Order.new(note: "a"); if @order.save then self.order &&= Order.new; @order.created_at.to_date end)
    (@order = Order.new(note: "a"); if @order.save then @order[:created_at] = nil; @order.created_at.to_date end)
    (@order = Order.new(note: "a"); if @order.save then Order.create(note: self); @order.created_at.to_date end)
    (@order = Order.new(note: "a"); if @order.save then Order.create { |one| one.note = self }; @order.created_at.to_date end)
    (@order = Order.new(note: "a"); if @order.save then Order.first!.touch; @order.created_at.to_date end)
    (@order = Order.new(note: "a"); if @order.save then Labels.create; @order.created_at.to_date end)
    (@order = Order.new(note: "a"); if @order.save then tap(&:anew); @order.created_at.to_date end)
    (order = Order.new(note: "a"); order.save!; order[:created_at] = nil; order.created_at.to_date)
    (order = Order.new(note: "a"); order.save!; order.write_attribute(:created_at, nil); order.created_at.to_date)
    (order = Order.new(note: "a"); order.save!; order.assign_attributes(created_at: nil); order.created_at.to_date)
    (order = Order.new(note: "a"); order.save!; order.attributes = { created_at: nil }; order.created_at.to_date)
  RUBY

  BESIDE = "  def anew = @order = Order.new\n  def through = anew\n  def create = anew\n  def touch = anew\n  def update = anew\n  attr_accessor :order\n"

  def test_the_columns_of_a_saved_record
    Shop.require!(self)
    lines = (HOLDS + REFUSED).lines(chomp: true)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/services/labels.rb", "class Labels\n#{lines.each_with_index.map { |line, at| "  def m#{at} = (#{line})\n" }.join}#{BESIDE}end\n")
      Probe.write(dir, "sig/labels.rbs", "class Labels\n  @order: Order & Order::_Unsaved\nend\n")
      out = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/labels.rb")[1]
      found = out.lines.grep(%r{\Aapp/services/labels\.rb}).map { lines[_1[/:(\d+):/, 1].to_i - 2] }.uniq
      assert_equal REFUSED.lines(chomp: true), found, out

      # A callback that ends the save without an error leaves the record new.
      Probe.write(dir, "app/models/concerns/held.rb", "module Held\n  def hold = raise(ActiveRecord::Rollback)\nend\n")
      out = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/labels.rb")[1]
      assert_equal lines, out.lines.grep(%r{\Aapp/services/labels\.rb}).map { lines[_1[/:(\d+):/, 1].to_i - 2] }.uniq, out
    end
  end

  # A helper of a test that ends with a save hands the saved record on.
  HANDED = <<~'RUBY'
    require "test_helper"
    class LabelsTest < ActiveSupport::TestCase
      test "a saved order" do
        Order.where(note: "a").find(paid("a").id)
        Order.where(note: "a").find(maybe("a").id)
        Order.where(note: "a").find(early("a").id)
        Order.where(note: "a").find(twice("a").id)
        Order.where(note: "a").find(paid("a").customer.id)
        paid("a").id.nmae
        Order.find((booked Customer.create!(name: "a")).id)
        order = booked Customer.create!(name: "a")
        order.created_at.year
        booked_order = booked Order.create!(note: "a")
        booked_order.name
        nested = Order.create! attributes_of made "a"
        nested.created_at.year
        nested.name
      end

      private
        def paid(note)
          Order.create!(note: note)
        end

        def booked(from) = Order.create!(note: "for #{from.id}")
        def made(name) = Customer.create!(name: name)
        def attributes_of(customer) = { note: customer.name }

        def maybe(note)
          Order.create(note: note)
        end

        def early(note)
          return Order.new if note.empty?
          Order.create!(note: note)
        end

        def twice(note)
          Order.create!(note: note)
        end
    end
  RUBY

  def test_a_method_that_hands_on_the_record_it_saved
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\nSigfactory.check_tests = true\n", mode: "a")
      Probe.write(dir, "test/models/labels_test.rb", HANDED)
      Probe.write(dir, "test/models/other_test.rb", "require \"test_helper\"\nclass OtherTest < ActiveSupport::TestCase\n  private\n    def twice(note) = Order.new\nend\n")
      out = Shop.sigfactory(dir, "check", "--no-baseline")[1]
      assert_equal [5, 6, 7, 8, 9, 14, 17], out.scan(%r{^test/models/labels_test\.rb:(\d+):}).flatten.map(&:to_i).uniq, out
    end
  end

  # On the class, `reorder` is the method of Rails, not the one below.
  def test_a_method_of_the_name_that_another_object_answers
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
      Probe.write(dir, "app/models/refund.rb", <<~'RUBY')
        class Refund < ApplicationRecord
          self.table_name = "orders"
          def reorder(text) = Refund.create!(note: text)
          def self.latest = reorder(placed_at: :desc).created_at
          def again = reorder("a").created_at.to_date
        end
      RUBY
      Probe.write(dir, "app/services/desk_pipes.rb", <<~'RUBY')
        class DeskPipes
          def fresh = Order.create!(note: "a")

          def stopped
            pipe = IO.popen(["cat"])
            Process.kill("TERM", pipe.pid)
          end

          def import(rows) = Order.create!(rows)
          def imported = import([{ note: "a" }]).id
          def row = { fresh: }
          def day = fresh.created_at.to_date
        end
      RUBY
      Probe.write(dir, "sig/desk_pipes.rbs", "class DeskPipes\n  def import: (untyped rows) -> Array[Order]\nend\n")
      out = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/refund.rb", "app/services/desk_pipes.rb")[1]
      assert_equal %w[refund.rb:4 desk_pipes.rb:9 desk_pipes.rb:10], out.scan(/((?:refund|desk_pipes)\.rb:\d+):/).flatten.uniq, out
    end
  end

  def test_who_may_write_an_instance_variable
    writers = ->(*texts) { Sigfactory::SavedRecords.rewriting(texts).call(:@order)&.grep(/\w/)&.sort }
    assert_equal %i[@order anew through], writers.call("def anew = @order = 1\ndef through(a) = a.anew\ndef other = @orders = @order\n", "@order = 2\n")
    assert_equal %i[@order], writers.call("def show = @order\n")
    assert_equal %i[@order a b c order=], writers.call("attr_accessor :name, :order\ndef a = (self.order = 1)\ndef b = ((self.order, x = 1, 2))\ndef c = (self.order ||= 1)\nattr_reader :order\n")
    assert_equal %i[@order a b c d], writers.call("define_method(:a) { @order = 1 }\nalias b a\nalias_method :c, :b\ndef d = send(:c)\n")
    assert_equal %i[@order a b], writers.call("def a(name) = instance_variable_set(name, 1)\ndef b(name) = send(name)\ndef c = send(:d)\n")
    ["instance_variable_set(:@order, 1)\n", "names = [\"@order\"]\n", "class_eval \"def a = @order = 1\"\n", "define_method(name) { @order = 1 }\n"].each do |text|
      assert_nil writers.call(text), text
    end
  end

  def test_a_rollback_that_no_save_can_meet
    [
      "Order.transaction { raise ActiveRecord::Rollback unless order.save }",
      "Order.transaction do\n  orders.each { |order| order.save || raise(ActiveRecord::Rollback) }\nend",
      "suppress(KeyError) { totals.fetch(:a) }", "# a Rollback", "order.save!"
    ].each { |text| refute Sigfactory::SavedRecords.undone?(text), text }
    [
      "raise ActiveRecord::Rollback", "after_create { raise ActiveRecord::Rollback }", "Order.transaction { }; raise ActiveRecord::Rollback",
      "Order.transaction { define_method(:hold) { raise ActiveRecord::Rollback } }", "Order.transaction { @hold = -> { raise ActiveRecord::Rollback } }",
      "Order.suppress { Order.create! }", 'raise "ActiveRecord::Rollback".constantize', "Order.send(:suppress) { order.save! }"
    ].each { |text| assert Sigfactory::SavedRecords.undone?(text), text }
  end

  def test_a_default_that_the_database_computes
    [
      %(    t.datetime "created_at", default: -> { "CURRENT_TIMESTAMP" }, null: false\n), %(    t.string "token", default: "a", null: false\n),
      "    status character varying DEFAULT 'paid'::character varying NOT NULL,\n", "ALTER TABLE ONLY orders ALTER COLUMN id SET DEFAULT nextval('orders_id_seq'::regclass);\n",
      "    created_at timestamp DEFAULT now() NOT NULL,\n"
    ].each { |text| refute Sigfactory::SavedRecords.computed?(text), text }
    [
      %(    t.uuid "token", default: -> { "gen_random_uuid()" }, null: false\n), "    token uuid DEFAULT gen_random_uuid() NOT NULL,\n",
      %(    "paid_at" datetime DEFAULT CURRENT_TIMESTAMP NOT NULL,\n)
    ].each { |text| assert Sigfactory::SavedRecords.computed?(text), text }
  end
end
