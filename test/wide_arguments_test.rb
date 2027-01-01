# frozen_string_literal: true

require "test_helper"

# An argument whose type is wider than what a query or a write takes. Each
# call that is reported no more has one beside it that stays, with its words.
class WideArgumentsTest < Minitest::Test
  # What stands in a method, with what the check says of it.
  HASHES = {
    "attributes = { name: text }; Customer.create!(attributes)" => nil,
    "attributes = { nmae: text }; Customer.create!(attributes)" => "Customer has no column nmae. Did you mean name?",
    "Customer.create!(given)" => nil,
    "Customer.new(given.merge(name: text))" => nil,
    "Customer.new(given.merge(nmae: text))" => "Customer has no column nmae.",
    "attributes = { name: text }; attributes[:nmae] = text; Customer.create(attributes)" => "Customer has no column nmae.",
    "attributes = { name: text, token: text }; attributes.delete(:token); Customer.create!(attributes)" => nil,
    "attributes = text ? { name: text } : { nmae: text }; Customer.create!(attributes)" => "Customer has no column nmae.",
    "attributes = { name: text }; Customer.first!.update!(attributes)" => nil,
    "attributes = { name: text }; Order.first!.update!(attributes)" => "Order has no column name.",
    "attributes = { name: text }; Customer.first!.update_columns(attributes)" => nil,
    "attributes = { name: text }; Order.first!.update_columns(attributes)" => "Order has no column name.",
    "Customer.where(given)" => nil,
    "Customer.where.not(given)" => nil,
    "Customer.find_or_create_by!(given)" => nil,
    "filters = { emial: text }; Customer.find_by(filters)" => "Customer has no column emial.",
    "attributes = { total: \"x\".to_sym }; Order.new(attributes)" => "Order.total takes Money or Integer, not Symbol.",
    "attributes = { customer: Customer.first!, note: text }; Order.new(attributes)" => nil,
    "sorted = { total: :desc }; Order.order(sorted)" => nil,
    "sorted = { totl: :desc }; Order.order(sorted)" => "Order has no column totl.",
    "Customer.create!(given, given)" => "Cannot find compatible overloading",
    "Customer.create!({ nmae: text })" => "Customer has no column nmae.",
    "Customer.create!(%w[a b].map { |one| { name: one, email: text } })" => nil,
    "Customer.create!(%w[a b].map { |one| { nmae: one, email: text } })" => "Customer has no column nmae.",
    "Customer.new([{ name: text, email: text }])" => "Cannot find compatible overloading",
    "attributes = { name: text }; Customer.new(attributes); attributes = { nmae: text }" => nil,
    "attributes = { nmae: text }; attributes = { name: text }; Customer.new(attributes)" => nil,
    "attributes = { name: text }; Customer.new(attributes); attributes[:nmae] = text" => nil,
    "attributes = { name: text }; [1].each { |attributes| attributes = { nmae: text } }; Customer.new(attributes)" => nil,
    "attributes = { nmae: text }; Customer.new(attributes); attributes.clear" => "Customer has no column nmae.",
    "[1].each { attributes = { name: text }; Customer.new(attributes) }; [1].each { attributes = { note: text }; Order.new(attributes) }" => nil,
    "attributes = { nmae: text, token: text }; attributes.delete(:token); Customer.new(attributes)" => "Customer has no column nmae.",
    "attributes = { name: nil, email: text }; Customer.new(attributes)" => "Cannot find compatible overloading",
    "attributes = { customer: Coupon.new, total: 3 }; Order.new(attributes)" => "Cannot find compatible overloading",
    "attributes = { customer: Coupon.new, total: 3 }; attributes.delete(:customer); Order.new(attributes)" => nil,
    "attributes = { customer: Vip.new, total: 3 }; Order.new(attributes)" => nil,
    "attributes = { status: \"padi\" }; Order.new(attributes)" => "Order.status takes",
    "attributes = { status: \"padi\", note: text }; Order.new(attributes)" => "Order.status takes",
    "attributes = { status: \"padi\" }.merge(status: \"paid\"); Order.new(attributes)" => nil,
    "attributes = { status: \"paid\" }.merge(status: \"padi\"); Order.new(attributes)" => "Order.status takes",
    "attributes = { total: \"x\", note: text }; Order.new(attributes)" => "Order.total takes Money or Integer, not String.",
    "filters = { status: %w[paid padi] }; Order.where(filters)" => "Order.status takes",
    "attributes = { status: \"paid\" }.merge({ status: \"padi\" }) { |_, old, _| old }; Order.new(attributes)" => nil,
    "attributes = { quantity: 3 }; Customer.new(attributes)" => "Customer has no column quantity.",
    "attributes = { name: text }; copy = attributes; attributes[:nmae] = text; Customer.new(copy)" => "Cannot find compatible overloading",
    "attributes = { name: text }; copy = attributes; copy[:nmae] = text; Customer.new(attributes)" => "Cannot find compatible overloading",
    "attributes = { name: text }; copy = attributes.dup; copy[:nmae] = text; Customer.new(attributes)" => nil,
    "attributes = { name: text }; build = -> { Customer.new(attributes) }; attributes = { nmae: text }; build.call" => "Cannot find compatible overloading",
    "attributes = { name: text }; build = -> { Customer.new(attributes) }; build.call" => nil,
    "attributes = { name: text }; Customer.new(attributes); Customer.create!(attributes)" => nil
  }.freeze

  NAMES = {
    "Customer.where(name: :alice)" => nil,
    "Customer.where.not(name: :alice)" => nil,
    "Customer.where(name: :alice, emial: text)" => "Customer has no column emial.",
    "Customer.where(name: :alice, id: :wrong)" => "Customer.id takes",
    "Customer.create!(name: :alice)" => "Customer.name takes",
    "Customer.find_or_create_by(name: :alice)" => "Customer.name takes",
    "Order.where(status: :padi)" => "Order.status takes",
    "Order.where(status: \"PAID\".downcase)" => nil,
    "Order.where(status: \"paid\".to_sym)" => nil,
    "Order.where(status: \"padi\".to_sym)" => "Order.status takes",
    "Order.where(status: %w[PAID].map(&:downcase))" => nil,
    "Order.where(status: \"PAID\".downcase, total: \"x\".to_sym)" => "Order.total takes Money or Integer, not Symbol.",
    "Order.where(status: \"PAID\".downcase, totl: 5)" => "Order has no column totl.",
    "Order.where(status: \"PAID\".length)" => "Order.status takes",
    "state = \"PAID\".downcase; name = state; name << \"x\"; Order.where(status: state)" => "Order.status takes",
    "Order.first!.update!(status: \"PAID\".downcase)" => nil,
    "Order.first!.update!(status: \"PAID\".downcase, total: nil)" => "Cannot find compatible overloading",
    "Order.first!.status = \"PAID\".downcase" => nil,
    "Order.first!.status = \"PAID\".length" => "Cannot pass a value of type `::Integer`",
    "state = \"padi\"; Order.first!.status = state" => "Cannot pass a value of type `::String`",
    "Order.order(\"total\".to_sym => :desc)" => nil,
    "Order.order(\"totl\".to_sym => :desc)" => "Cannot pass a value of type `::Symbol`",
    "Order.order(\"TOTAL\".downcase => :dsc)" => "Cannot pass a value of type `::Symbol`",
    "Order.order(created_at: \"DESC\".downcase)" => nil,
    "Order.order(:status, \"total\".to_sym => :desc)" => nil,
    "Order.order(:statu, \"total\".to_sym => :desc)" => "Order has no column statu.",
    "%w[paid padi].each { |state| Order.where(status: state) }" => "Order.status takes",
    "state = \"PAID\"; state = state.downcase; Order.where(status: state)" => nil,
    "Painter.new.paint(\"RED\".downcase)" => "Cannot pass a value of type `::String`"
  }.freeze

  # Rails reads the id of each record in a list.
  RECORDS = {
    "Order.where(id: [Order.first!, Order.last!])" => nil,
    "first = Order.first!; Order.where(id: [first], note: text)" => nil,
    "Order.where(customer_id: [Customer.first!, Vip.new])" => nil,
    "Order.where.not(id: [Order.first!, Order.first!.id])" => nil,
    "Order.where(id: [Order.first!], totl: 5)" => "Order has no column totl.",
    "Order.where(id: [Customer.first!])" => "Order.id takes",
    "Order.where(id: [Order.first!, Customer.first!])" => "Order.id takes",
    "Order.where(id: [Order.first])" => nil,
    "Order.where(id: Order.first!)" => nil,
    "Order.where.not(customer_id: Customer.first)" => nil,
    "Order.find_by(id: Order.first, note: text)" => nil,
    "Order.where(id: Order.first, totl: 5)" => "Order has no column totl.",
    "Order.where(id: Customer.first)" => "Order.id takes",
    "Order.where(note: Order.first!)" => "Order.note takes",
    "Order.where(id: Order.new)" => "Order.id takes",
    "Order.find_or_create_by(id: Order.first!)" => "Order.id takes",
    "Order.new(customer_id: Customer.first!)" => "Order.customer_id takes",
    "Order.where(customer_id: [Order.first!])" => "Order.customer_id takes",
    "Order.where(note: [Order.first!])" => "Order.note takes",
    "Order.new(customer_id: [Customer.first!])" => "Order.customer_id takes"
  }.freeze

  def said(calls)
    body = calls.keys.each_with_index.map { |code, index| "  def self.call#{index}(text, **given) = (#{code})\n" }.join
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/models/holder.rb"), "class Holder\n#{body}end\n")
      File.write(File.join(dir, "app/models/vip.rb"), "class Vip < Customer\nend\n")
      File.write(File.join(dir, "app/models/painter.rb"), "class Painter\n  def paint(color) = color\nend\n")
      File.write(File.join(dir, "sig/painter.rbs"), "class Painter\n  def paint: (\"red\" | \"blue\" color) -> String\nend\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/holder.rb")
      lines = out.lines.filter_map { [Integer($1) - 2, $2] if _1 =~ /\Aapp\/models\/holder\.rb:(\d+):\d+: \[\w+\] (.*)/ }
      calls.keys.each_with_index.to_h { |code, index| [code, lines.select { _1.first == index }.map(&:last)] }.then { [_1, out + err] }
    end
  end

  def assert_said(calls)
    found, out = said(calls)
    assert_equal calls, calls.to_h { |code, words| [code, found[code].empty? ? nil : (words && found[code].find { _1.start_with?(words) } ? words : found[code])] }, out
  end

  def test_a_hash_from_a_variable_is_refused_only_for_a_name_the_text_shows = assert_said(HASHES)

  def test_a_record_of_the_parent_can_supply_an_id_of_another_type
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FileUtils.cp_r(File.join(__dir__, "probes/library-values/record_id/app/."), File.join(dir, "app"))
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/look.rb")
      assert_equal 4, out.lines.count { _1.start_with?("app/models/look.rb:") }, out + err
    end
  end

  def test_a_text_that_may_give_a_record_another_id
    plain = ->(text, path = "app/models/a.rb") { Sigfactory::WideArguments.plain_ids?({ path => text }) }
    assert plain.("class Order\n  def note = id\nend\n")
    assert plain.("class Order\n  attribute :id, :order_id\nend\n")
    assert plain.("create_table :orders, primary_key: \"code\"\n", "db/schema.rb")
    ["class Order\n  def id = code\nend\n", "class Order\n  define_method(\"i\" + \"d\") { code }\nend\n", "class Order\n  define_method(name) { code }\nend\n",
     "module Coded\n  attr_reader :id\nend\n", "class Order\n  alias id code\nend\n", "Order.primary_key = :code\n", "belongs_to :order, primary_key: :code\n",
     "def order.respond_to?(name) = false\n"].each { |text| refute plain.(text), text }
  end

  def test_the_sentence_names_the_key_that_is_wrong_beside_a_writer
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/models/letter.rb"), <<~RUBY)
        class Letter < ApplicationRecord
          self.table_name = "orders"
          def memo=(text)
            self.note = text
          end
          def self.a = create!(note: 5, memo: "x")
          def self.b = create!(note: 5, mmo: "x")
          def self.c = create!(note: "5", memo: "x")
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/letter.rb")
      assert_equal [["6", "Letter.note takes String, not Integer."], ["7", "Letter has no column mmo."]], out.scan(/^app\S+?:(\d+):\d+: \[error\] (Letter[^(]+?\.)(?: \(|$)/), out + err
    end
  end

  def integer_keys(dir)
    %w[order line_item customer].each do |name|
      path = File.join(dir, "app/models/#{name}.rb")
      File.write(path, File.readlines(path).reject { _1.match?(/attribute :(?:id|order_id|customer_id), /) }.join)
    end
  end

  def test_the_integer_belongs_to_an_associated_record
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      integer_keys(dir)
      File.write(File.join(dir, "app/models/look.rb"), <<~RUBY)
        class Look
          def self.call
            saved = Order.first!
            other = Customer.first!
            LineItem.where(order: saved.id)
            LineItem.find_by(order: saved.id)
            LineItem.find_by!(order: saved.id)
            LineItem.find_by(order: other.id)
            LineItem.find_by(order: 4)
            LineItem.new(order: saved.id)
            LineItem.find_by(order: saved.id, skk: 3)
            LineItem.find_by(order: saved.id, sku: 5)
            LineItem.find_by(order: saved.id, sku: saved.id)
          end
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/look.rb")
      assert_equal [8, 9, 10, 11, 12, 13], out.lines.filter_map { _1[%r{^app/models/look.rb:(\d+):}, 1]&.to_i }.sort, out + err
      assert_includes out, "LineItem has no column skk."
      assert_includes out, "LineItem.sku takes"
    end
  end

  def test_a_key_can_itself_answer_id
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.open(File.join(dir, "app/models/typed_id.rb"), "a") do |file|
        file.puts "\nclass TypedId\n  attr_accessor :id\nend"
      end
      File.write(File.join(dir, "app/models/look.rb"), <<~RUBY)
        class Look
          def self.call
            saved = Order.first!
            LineItem.where(order: saved.id)
            LineItem.find_by(order: saved.id)
            LineItem.find_by!(order: saved.id)
          end
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/look.rb")
      assert_equal [4, 5, 6], out.lines.filter_map { _1[%r{^app/models/look.rb:(\d+):}, 1]&.to_i }.sort, out + err
    end
  end

  def test_an_extended_relation_can_require_the_record
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      integer_keys(dir)
      File.open(File.join(dir, "app/models/line_item.rb"), "a") do |file|
        file.puts <<~RUBY

          class LineItem
            module Search
              def where!(conditions, *rest)
                return super unless conditions.is_a?(Hash) && conditions.key?(:order)
                super(order_id: conditions.fetch(:order).id)
              end
            end
            default_scope { extending(Search) }
          end
        RUBY
      end
      File.write(File.join(dir, "app/models/look.rb"), <<~RUBY)
        class Look
          def self.call
            saved = Order.first!
            LineItem.where(order: saved.id)
          end
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/look.rb")
      assert_equal [4], out.lines.filter_map { _1[%r{^app/models/look.rb:(\d+):}, 1]&.to_i }.sort, out + err
    end
  end

  def test_an_application_can_require_the_record_in_its_finder
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      integer_keys(dir)
      File.open(File.join(dir, "app/models/line_item.rb"), "a") do |file|
        file.puts "\nclass LineItem\n  def self.find_by(order:) = super(order_id: order.id)\nend"
      end
      File.write(File.join(dir, "sig/custom.rbs"), "class LineItem\n  def self.find_by: (order: Order) -> LineItem?\nend\n")
      File.write(File.join(dir, "app/models/look.rb"), <<~RUBY)
        class Look
          def self.call
            saved = Order.first!
            LineItem.find_by(order: saved.id)
            LineItem.find_by(order: saved)
            LineItem.find_by!(order: saved.id)
          end
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/look.rb")
      assert_equal [4, 6], out.lines.filter_map { _1[%r{^app/models/look.rb:(\d+):}, 1]&.to_i }, out + err
    end
  end

  def test_a_foreign_key_can_serialize_a_different_id
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      model = File.join(dir, "app/models/line_item.rb")
      File.write(model, File.read(model).sub("Order::Id.type", "Customer::Id.type"))
      File.write(File.join(dir, "app/models/look.rb"), <<~RUBY)
        class Look
          def self.call
            saved = Order.first!
            LineItem.where(order: saved.id)
            LineItem.find_by(order: saved.id)
            LineItem.find_by!(order: saved.id)
          end
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/look.rb")
      assert_equal [4, 5, 6], out.lines.filter_map { _1[%r{^app/models/look.rb:(\d+):}, 1]&.to_i }.sort, out + err
    end
  end

  def test_the_primary_key_can_change_after_boot
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      path = "app/models/look.rb"
      FileUtils.cp(File.join(__dir__, "probes/library-values/record_id_after_boot", path), File.join(dir, path))
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", path)
      found = out.lines.filter_map { _1[%r{^app/models/look.rb:(\d+):.*Order\.id takes}, 1] }
      assert_equal %w[8 9], found, out + err
    end
  end

  def test_a_list_of_records_stands_for_their_ids = assert_said(RECORDS)

  def test_a_text_for_a_list_of_names_is_refused_only_where_none_can_fit = assert_said(NAMES)
end
