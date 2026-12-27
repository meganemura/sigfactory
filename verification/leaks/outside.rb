# frozen_string_literal: true

# Run with bundle exec ruby verification/leaks/run.rb --outside
# Load the second file only in the witness process. The checker reads the
# library alone. Require the report to point at the write in that file.
module Outside
  LIBRARY = <<~RUBY_SOURCE
    class Desk
      attr_reader :item
      def initialize(item)
        raise unless String === item
        @item = item
      end
    end
  RUBY_SOURCE
  SIGNATURE = <<~RBS
    class Desk
      @item: String
      def item: () -> untyped
      def initialize: (untyped item) -> void
    end
  RBS
  CASES = {
    subclass: ["class Small < Desk\n  def initialize(item) = @item = item\nend", "Small.new(7)", 2],
    alias: ["Base = Desk\nclass Small < Base\n  def initialize(item) = @item = item\nend", "Small.new(7)", 3],
    writer: ["class Desk\n  attr_writer :item\nend", "box.item = 7; box", 2],
    named: ["def fill(box) = box.instance_variable_set(:@item, 7)", "fill(box); box", 1],
    block: ["def fill(box) = box.instance_eval { @item = 7 }", "fill(box); box", 1],
    computed: ["def fill(box, key) = box.instance_variable_set(key, 7)", "fill(box, :@item); box", 1],
    read: ["def read(box) = box.instance_variable_get(:@item)", "read(box); box", nil],
    other: ["def fill(box) = box.instance_variable_set(:@other, 7)", "fill(box); box", nil]
  }.freeze

  def self.cases
    %w[test/setup.rb spec/setup_spec.rb bin/demo script/demo.rb Rakefile].flat_map do |path|
      header = path.start_with?("bin/") ? "#!/usr/bin/env ruby\n" : ""
      CASES.map do |kind, (body, expression, line)|
        files = { "lib/desk.rb" => LIBRARY, path => header + body + "\n" }
        check = "load #{path.inspect}; box = Desk.new('ok'); (#{expression}).item == #{line ? '7' : "'ok'"}"
        example = Examples::Example.new("#{path}/#{kind}", files, SIGNATURE, 2, check)
        [example, line && "#{path}:#{line + header.lines.size}"]
      end
    end
  end
end
