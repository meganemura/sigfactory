# frozen_string_literal: true

CASES = [
  ["control", "", ""],
  ["bound", "", "c.method(:loud).call(5)"],
  ["unbound", "", "Cart.instance_method(:loud).bind_call(c, 5)"],
  ["forward", "", "c.public_send(:method, :loud).call(5)"],
  ["alias", "alias expose loud; public :expose", "c.expose(5)"],
  ["copy", "define_method(:expose, instance_method(:loud))", "c.expose(5)"],
  ["symbol", "", "c.method(:'loud').to_proc[5]"],
  ["names", "", "c.method(%w[lo ud].join).call(5)"]
].map do |name, extra, call|
  source = <<~SRC
    class Cart
      def show = loud("a")
      def title = @title
      private def loud(text) = @title = text
      #{extra}
    end
    class Run
      def self.go(c)
        #{call}
        c.title
      end
    end
  SRC
  [name, source, "c = Cart.new; c.show; Run.go(c)", "Cart#title"]
end
