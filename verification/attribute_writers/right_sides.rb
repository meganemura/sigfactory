# frozen_string_literal: true

# What a checker says about the right side of an assignment (`self.name = {}`)
# under each type that an attribute writer may be given. The value of an
# assignment is its right side, whatever the method gives back, so a line that
# only one of the types brings is about the type and not about the code.
#
#   ruby right_sides.rb FOLDER          writes one small project per type
#   steep check --severity-level=hint   in each folder, or the same of scarp
#
# FOLDER is new.
require "fileutils"

VALUES = [
  "[]", "{}", "[[]]", "{ a: [] }", "->(x) { x.foo }", "->(x, y = nil) { [] }", "proc { |x| x.foo }", "lambda { |x| x }",
  "nil", "[nil]", "method(:puts)", ":a", "[1, \"a\"]", "(rand > 1 ? [] : nil)", "[].freeze", "Hash.new { |h, k| h[k] = [] }",
  "Hash.new(0)", "Set.new", "other.name", "x", "if x then 1 end", "case x when 1 then [] else {} end", "begin; 1; rescue; []; end",
  "(while x do break end)", "*x", "1, 2", "\"a\#{x}\"", "1..", "->() {}", "x&.foo", "yield", "raise(\"a\")", "(return 1 if x)",
  "__method__", "x || []", "x ? {} : []", "[*x]", "{ **x }", "{ x => 1 }", "[x].map { |y| y.foo }", "[].map { |y| y.foo }",
  "[].each_with_object({}) { |y, h| h[y] = 1 }", "Struct.new(:a)", "Class.new { def a = 1 }", "%w[a b]", "-> { _1.foo }",
  "-> { it.foo }", "other.name = []", "proc { [] }"
].freeze
TYPES = {
  "untyped" => "(untyped) ?{ (?) -> untyped } -> untyped",
  "generic" => "[Value] (Value) ?{ (?) -> untyped } -> Value",
  "generic_then_untyped" => "[Value] (Value) ?{ (?) -> untyped } -> Value | (untyped) ?{ (?) -> untyped } -> untyped",
  "untyped_argument" => "[Value] (Value | untyped) ?{ (?) -> untyped } -> Value"
}.freeze

root = File.expand_path(ARGV.fetch(0))
raise "#{root} is there" if File.exist?(root)

TYPES.each do |name, type|
  app = File.join(root, name)
  FileUtils.mkdir_p([File.join(app, "lib"), File.join(app, "sig")])
  File.write(File.join(app, "Steepfile"), "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n")
  File.write(File.join(app, "sig/use.rbs"), <<~RBS)
    class Box
      def name=: #{type}
      def name: () -> untyped
    end
    class Use < Box
    #{VALUES.each_index.map { |at| "  def on_self#{at}: (untyped x, untyped other) ?{ (?) -> untyped } -> untyped\n  def on_other#{at}: (untyped x, Box other) ?{ (?) -> untyped } -> untyped" }.join("\n")}
    end
  RBS
  File.write(File.join(app, "lib/use.rb"), "class Use < Box\n#{VALUES.each_with_index.map { |value, at| <<~RUBY }.join}end\n")
      def on_self#{at}(x, other)
        self.name = #{value}
      end
      def on_other#{at}(x, other)
        other.name = #{value}
        1
      end
    RUBY
end
