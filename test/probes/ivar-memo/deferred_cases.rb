# frozen_string_literal: true

# A deferred call of instance_variable_set: enum_for keeps the name, and `each`
# sends it. Only "unused" and "unrelated" return 1.
CASES = {
  "to_enum" => "to_enum(:instance_variable_set, :@x, 's').to_a",
  "send" => "enum_for(:send, :instance_variable_set, :@x, 's').each {}",
  "computed" => "op = :instance_variable_set; enum_for(op, :@x, 's').to_a",
  "alias" => "later(:instance_variable_set, :@x, 's').each {}",
  "proc" => "forward(&:instance_variable_set)",
  "to_proc" => ":instance_variable_set.to_proc.call(self, :@x, 's')",
  "unused" => "enum_for(:instance_variable_set, :@x, 's')",
  "unrelated" => "to_enum(:instance_variable_set, :@other, 's').each {}"
}.map do |label, body|
  source = <<~SRC
    class Q
      def initialize = (@x = false)
      def get
        @x ||= 1
      end
      #{"alias later enum_for" if label == "alias"}
      #{"def forward; yield self, :@x, 's'; end" if label == "proc"}
      def put
        #{body}
      end
    end
    class Use
      def run; q=Q.new; q.put; q.get; end
    end
  SRC
  [label, source, "Use.new.run", "Q#get"]
end
