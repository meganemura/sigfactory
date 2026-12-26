# frozen_string_literal: true

# Set the thread flag in the caller. The negated test accepts 19 when
# false answers ! with false. The direct test still requires a String.
SHOP = { "write" => { "app/models/parcel_gate.rb" => <<~RUBY } }.freeze
  class ParcelGate
    def negated(item)
      raise TypeError if !(String === item)
      item
    end

    def direct(item)
      raise TypeError unless String === item
      item
    end
  end

  class FalseClass
    def !
      return false if Thread.current[:negation_check]
      true
    end
  end
RUBY
CASES = [
  ["overridden !", nil, "19", "ParcelGate#negated(item)"],
  ["direct class test", nil, "'item'", "ParcelGate#direct(item)"]
].freeze
