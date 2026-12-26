# frozen_string_literal: true

# A second look at the repairs: other ways to give the constant, the value, or
# the raise. GateE#plain and AgainDoor#same are controls and stay typed.
SHOW = %w[gate_e again_door null_door badge_use]
KS = (30..44).map { "K#{_1}" }
TAKES = [30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41].freeze
WRITE = KS.to_h { |k| ["app/models/#{k.downcase}.rb", "class #{k}\nend\n"] }.merge(
  "app/models/gate_e.rb" => "class GateE\n  def self.arm = include(Late41)\n" + (TAKES + [44]).map { |n| "  def #{n == 44 ? "plain" : "take#{n}"}(row)\n    raise TypeError unless K#{n} === row\n    1\n  end\n" }.join + "end\n",
  "app/models/late37.rb" => "module Late37\n  class K37\n  end\nend\n",
  "app/models/late38.rb" => "module Late38\n  class K38\n  end\nend\n",
  "app/models/late39.rb" => "module Late39\n  class K39\n  end\nend\n",
  "app/models/over39.rb" => "module Over39\n  include Late39\nend\n",
  "app/models/late40.rb" => "module Late40\n  class K40\n  end\nend\n",
  "app/models/late41.rb" => "module Late41\n  class K41\n  end\nend\n",
  "lib/late_e.rb" => <<~R,
    GateE.class_eval("K30 = Integer")
    GateE.class_eval <<~T
      K31 = Integer
    T
    class GateE
      K32 ||= Integer
      for K33 in [Integer] do end
      begin
        raise "x"
      rescue => K34
      end
      K35, * = [Integer]
    end
    GateE::K36 = Struct.new(:x)
    GateE.send(:include, Late37)
    GateE.class_eval { include Late38 }
    GateE.include(Over39)
    mod = Late40
    GateE.include(mod)
    GateE.arm
  R
  "app/models/again_door.rb" => <<~R,
    class AgainDoor
      def same(row)
        tries = 0
        begin
          raise TypeError unless Customer === row
          1
        rescue TypeError
          tries += 1
          retry if tries < 3
          raise
        end
      end

      def rest(*rows)
        rows.each { |row| raise TypeError unless Customer === row }
        1
      rescue TypeError
        rows = [Customer.first!]
        retry
      end

      def emptied(*rows)
        rows.each { |row| raise TypeError unless Customer === row }
        1
      rescue TypeError
        rows.clear
        retry
      end

      def kept(row)
        @row = row
        begin
          raise TypeError unless Customer === @row
        rescue TypeError
          @row = Customer.first!
          retry
        end
        1
      end

      def turned(row)
        [1].each do
          raise TypeError unless Customer === row
        rescue TypeError
          row = Customer.first!
          redo
        end
        1
      end

      def and_back(row)
        old = row
        begin
          raise TypeError unless Customer === row
        rescue TypeError
          row = Customer.first!
          retry
        end
        row = old
        row.to_s
        1
      end

      def named(row:)
        raise TypeError unless Customer === row
        1
      rescue TypeError
        row = Customer.first!
        retry
      end

      def looped(row)
        until Customer === row
          row = Customer.first!
        end
        1
      end

      def again(row)
        raise TypeError unless Customer === row
        1
      rescue TypeError
        again(Customer.first!)
      end
    end
  R
  "app/models/null_door.rb" => "class NullDoor\n  def opt(row)\n    raise TypeError unless row.nil? || Customer === row\n    1\n  end\nend\n",
  "app/models/badge_use.rb" => "class BadgeUse\n  def give\n    Current.badge = Customer.first!\n  end\n\n  def other\n    Current.badge = Order.first!\n  rescue TypeError\n    Current.badge\n  end\n\n  def read = Current.badge\nend\n",
  "app/models/current.rb" => File.read("#{CHECKOUT}/test/fixture/shop/app/models/current.rb").sub(/^end\s*\z/, "\n  attribute :badge\n  def badge=(value)\n    raise TypeError unless Customer === value\n    super\n  end\nend\n")
)
RUNNER = <<'R'
Customer.first || Customer.new(email: "a@b", name: "x").save(validate: false)
Order.first || Order.new(customer_id: Customer.first.id).save(validate: false)
GateE
require "delegate"
begin; load "./lib/late_e.rb"; rescue Exception => e; puts "late #{e.message}"; end
t = ->(k, m, o, *v, **w) { begin; Timeout.timeout(3) { o.public_send(m, *v, **w) }; puts "TAKES #{k}##{m} #{(v[0] || w[:row]).class}"; rescue Exception => e; puts "raises #{k} #{m} #{e.class}"; end }
g = GateE.new
{30=>1,31=>1,32=>1,33=>1,34=>nil,35=>1,36=>GateE::K36.new(1),37=>Late37::K37.new,38=>Late38::K38.new,39=>Late39::K39.new,40=>Late40::K40.new,41=>Late41::K41.new}.each { |n, v| t.("GateE", :"take#{n}", g, v) }
a = AgainDoor.new
%i[same rest emptied kept turned and_back looped again].each { |m| t.("AgainDoor", m, a, 1) }
t.("AgainDoor", :named, a, row: 1)
t.("NullDoor", :opt, NullDoor.new, SimpleDelegator.new(nil)); t.("NullDoor", :opt, NullDoor.new, DelegateClass(Customer).new(nil))
u = BadgeUse.new; u.give; puts "read #{u.read.class}, after an order #{u.other.class}"
R
