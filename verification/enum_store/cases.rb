# frozen_string_literal: true

# Run bin/probe verification/enum_store/cases.rb. Calling `each` invokes
# the deferred setter, even though instance_variable_set never yields.
CASES = {
  "unset" => "",
  "nil" => "def initialize = (@x = nil)",
  "false" => "def initialize = (@x = false)",
  "integer" => "def initialize = (@x = 2)",
  "reset elsewhere" => "def reset = (@x = nil)"
}.map do |label, init|
  source = <<~SRC
    class Q
      #{init}
      def get
        @x ||= 1
      end
      def put
        enum_for(:instance_variable_set, :@x, 's').each {}
      end
    end
    class Use
      def run; q=Q.new; q.put; q.get; end
    end
  SRC
  [label, source, "Use.new.run", "Q#get"]
end
