# frozen_string_literal: true

# A module that answers every name, which a method mixes into nil after the
# boot. It has a shop of its own, since it takes the rule away for each name.
SHOP = { "write" => {
  "app/models/gone.rb" => "module Gone\n  def method_missing(*) = 1\n  def respond_to_missing?(*) = true\nend\n",
  "app/services/nil_probe.rb" => <<~RUBY
    class NilProbe
      def text = "ab".slice(Order.count + 9)
      def run
        x = text
        x.upcase
      end
      def start
        NilClass.include(Gone)
      end
    end
  RUBY
} }.freeze
CASES = [["a module with method_missing is mixed in later", nil, "1", "NilProbe#run"]].freeze
