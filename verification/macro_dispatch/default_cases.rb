# frozen_string_literal: true
CASES = {
  "positional" => ['extra = (name = :size)', ''],
  "keyword" => ['extra: (name = :size)', ''],
  "closure" => ['extra = -> { name = :size }.call', ''],
  "explicit" => ['extra = (name = :size)', ', nil'],
  "control" => ['extra = nil', '']
}.map do |label, (param, arg)|
  src = <<~SRC
    class Pic
      def size = 1
      def self.mk(name, #{param})
        class_eval("def \#{name} = 'x'")
      end
      mk(:other#{arg})
    end
  SRC
  [label,src,"Pic.new.size","Pic#size"]
end
