# frozen_string_literal: true

CASES = ['k = Kernel; k.load "extras/price.rb"', 'load "extras//price.rb"',
         'send("lo" + "ad", "extras/price.rb")', 'Kernel.method(:load).call("extras/price.rb")'].map do |loader|
  text = <<~RUBY
    class Box
      def start = put("ok")
      private def put(value) = value || "empty"
      def self.read
        Dir.chdir(File.expand_path("..", __dir__)) { #{loader} }
      end
    end
  RUBY
  [loader, { "box.rb" => text, "../extras/price.rb" => "class Box; def extra = put(7); end" }, "Box.read; Box.new.extra", "Box#put"]
end
