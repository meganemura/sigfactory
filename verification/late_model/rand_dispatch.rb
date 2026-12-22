# frozen_string_literal: true
require "test_helper"

class RangeDispatch < Minitest::Test
  def test_range
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      text = <<~SRC
        class Dice
          def roll
            rand(1..6).succ
          end
          def reversed
            rand(6..1).succ
          end
        end
      SRC
      replacement = 'def Dice.change = define_method("ra" + "nd") { |*| nil }'
      klass = Module.new.module_eval(text + replacement + "\nDice.change\nDice")
      %i[roll reversed].each do |name|
        error = assert_raises(NoMethodError) { klass.new.public_send(name) }
        assert_nil error.receiver
        assert_equal :succ, error.name
      end
      Probe.write(root, "app/models/dice.rb", text + replacement + "\n")
      status, out, err = Shop.sigfactory(root, "check", "--no-baseline", "app/models/dice.rb")
      puts out, err
      assert_operator status, :>, 0
      assert_match %r{app/models/dice.rb:6:.*succ}, out
      assert_match %r{app/models/dice.rb:3:.*succ}, out
    end
  end
end
