# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# A check of a parameter's class at the head of a method gives the parameter
# its type in a booted app. The class here is invented; the shop boots with it.
class ClassChecksShopTest < Minitest::Test
  GATE = <<~RUBY
    class Gate
      def enter(customer)
        raise TypeError unless Customer === customer

        customer.email
      end

      def maybe(customer)
        raise TypeError unless customer.nil? || customer.is_a?(Customer)

        customer&.email
      end

      def named(label:, size: 1)
        raise TypeError unless String === label && Integer === size

        label * size
      end

      def timed(at)
        raise TypeError unless Time === at

        at.year
      end

      def either(row)
        raise TypeError unless Customer === row || Order === row

        row.id
      end

      def let(customer)
        return unless Customer === customer

        customer.email
      end

      # A class below answers it with no check.
      def open(customer)
        raise TypeError unless Customer === customer

        customer.email
      end
    end
  RUBY
  SIDE = "class SideGate < Gate\n  def open(customer) = 1\nend\n"
  STARTER = <<~RUBY
    class GateStart
      def self.right = Gate.new.enter(Customer.first!)

      def self.wrong = Gate.new.enter(Order.first!)

      # A library that holds one may call it, so its calls here are not all of them.
      def self.shelved = Rails.cache.write("gate", Gate.new)
    end
  RUBY
  LEANS = "whose class a check with is_a? or nil? settles: #{Sigfactory::ClassChecks::PREMISE}"

  def test_a_check_at_the_head_gives_the_parameter_its_class
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      { "gate" => GATE, "side_gate" => SIDE, "gate_start" => STARTER }.each { |name, text| Probe.write(dir, "app/models/#{name}.rb", text) }
      config = File.join(dir, Sigfactory::Init::CONFIG)
      File.write(config, "\nSigfactory.infer_types = true\n", mode: "a")
      taken = { "enter" => "::Customer customer", "maybe" => "::Customer? customer", "named" => "label: ::String, ?size: ::Integer", "timed" => "::Sigfactory::_Needs_year at", "either" => "::Sigfactory::_Needs_id row", "let" => "untyped customer", "open" => "untyped customer" }
      assert_equal taken, takes(dir)

      # The caller that passes an order is told so, at its own line.
      _status, out, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal ["app/models/gate_start.rb:4"], out.lines.grep(/gate/).map { _1[/\A[^:]+:\d+/] }.uniq, out
      _status, out, = Shop.sigfactory(dir, "assumed")
      assert_includes out.lines(chomp: true), "1 parameter #{LEANS}"

      # Withdrawn, a check that asks the value itself says nothing.
      File.write(config, "Sigfactory.does_not_hold #{Sigfactory::ClassChecks::PREMISE.inspect}\n", mode: "a")
      assert_equal taken.merge("maybe" => "(::Sigfactory::_Needs_email & ::Object)? customer"), takes(dir)

      # A class that answers === for itself, in a text that no boot runs.
      Probe.write(dir, "lib/late_gate.rb", "def Customer.===(_other) = true\n")
      assert_equal "::Sigfactory::_Needs_email customer", takes(dir)["enter"]
    end
  end

  def test_only_the_same_checked_local_can_supply_the_result
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/models/theme_reader.rb", <<~RUBY)
        class ThemeReader
          def theme(data)
            value = data["theme"]
            raise TypeError unless String === value
            value
          end

          def replaced(data)
            value = data["theme"]
            raise TypeError unless String === value
            value = data["other"]
            value
          end

          def different(data)
            value = data["theme"]
            other = data["other"]
            raise TypeError unless String === value
            other
          end

          def captured(data)
            value = data["theme"]
            change = -> { value = data["other"] }
            raise TypeError unless String === value
            change.call
            value
          end
        end
      RUBY
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      status, _out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      result = File.read(File.join(dir, "sig/sigfactory/theme_reader.rbs"))
      assert_match(/def theme: .* -> ::String$/, result)
      %w[replaced different captured].each { |name| assert_match(/def #{name}: .* -> untyped$/, result) }
    end
  end

  def takes(dir)
    status, _out, err = Shop.sigfactory(dir, "rbs")
    assert_equal 0, status, err
    File.read(File.join(dir, "sig/sigfactory/gate.rbs")).scan(/def (\w+): \((.*?)\) (?:\?\{|\{|->)/).to_h
  end
end
