# frozen_string_literal: true

# A write through a reader of self (`self.name ||= 5`) calls the reader and
# the writer, and no plain call says so. In a block that instance_eval runs,
# self is another object, so the private writer's parameter takes the value.
CASES = {
  "||=" => ["name", "self.name ||= 5"],
  "&&=" => ["name", "self.name &&= 5", "1"],
  "+=" => ["name", "self.name += 5", "1"],
  "a target" => ["name", "self.name, @rest = 5, 6"],
  "a rescue" => ["name", "begin; raise ArgumentError; rescue => self.name; end"]
}.map do |form, (name, code, held)|
  source = <<~RUBY
    class Cart
      def show = self.#{name} = "a"
      def title = @title
      private def #{name} = #{held || "nil"}
      private def #{name}=(text)
        @title = text
      end
    end
    class Other
      def go(cart) = cart.instance_eval { #{code} }
      def #{name} = 1
      def #{name}=(value)
        @last = value
      end
    end
  RUBY
  ["OW #{form}", source, "c = Cart.new; Other.new.go(c); c.title", "Cart#title"]
end.freeze
