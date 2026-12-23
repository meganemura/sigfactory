# frozen_string_literal: true

# The right sides that code in the wild hands an attribute writer, where the
# built rule takes them for plain (KeptArguments.plain?), under the two types
# that the writer may have. A line that only the generic type brings is a new
# line in right code.
#
#   SIGFACTORY=<checkout> CHECKER=scarp|steep ruby found_sides.rb FOLDER GEMS...
#
# With ALL=1 it also takes the right sides that the rule leaves out, which have
# to bring lines. FOLDER is new, and GEMS are folders to read Ruby files from.
require "fileutils"
require "open3"
$LOAD_PATH.unshift File.join(ENV.fetch("SIGFACTORY"), "lib")
require "sigfactory"
require "sigfactory/kept_arguments"

folder = File.expand_path(ARGV.shift)
raise "#{folder} is there" if File.exist?(folder)

values = {}
seen = 0
Dir[*ARGV.map { File.join(_1, "**/*.rb") }].each do |path|
  text = File.read(path, encoding: "UTF-8")
  next unless text.valid_encoding? && text.match?(/\.\w+ (?:\|\||&&|\+)?= /)

  nodes = [Prism.parse(text).value]
  while (node = nodes.pop)
    nodes.concat(node.compact_child_nodes)
    operator, value =
      case node
      when Prism::CallNode then ["=", node.arguments] if node.attribute_write? && node.arguments && node.name != :[]=
      when Prism::CallOrWriteNode then ["||=", node.value]
      when Prism::CallAndWriteNode then ["&&=", node.value]
      when Prism::CallOperatorWriteNode then ["#{node.binary_operator}=", node.value]
      end
    next unless value

    seen += 1
    next unless ENV["ALL"] || Sigfactory::KeptArguments.plain?(value)

    inner = [value]
    locals = []
    whole = inner.all? do |each|
      inner.concat(each.compact_child_nodes)
      locals << each.name if each.is_a?(Prism::LocalVariableReadNode)
      !(each.respond_to?(:opening) && each.opening.to_s.start_with?("<<")) && !each.is_a?(Prism::ItLocalVariableReadNode)
    end
    values[[operator, value.slice]] = locals.uniq.reject { _1.to_s.match?(/\A_\d\z/) } if whole && value.slice.bytesize < 400
  end
end
puts "#{seen} assignments, #{values.size} different plain ones"

TYPES = { "untyped" => "(untyped) ?{ (?) -> untyped } -> untyped", "generic" => "[Value] (Value) ?{ (?) -> untyped } -> Value" }.freeze
bodies = values.map { |(operator, value), locals| [value, "(#{(locals + ["other"]).uniq.join(", ")})\n    self.name #{operator} #{value}\n    other.name #{operator} #{value}\n    nil\n  end\n"] }
bodies = bodies.select { |_, body| Prism.parse("class Box\n  def a#{body}end").success? }
said = TYPES.to_h do |name, type|
  lines = bodies.each_slice(300).with_index.flat_map do |slice, at|
    root = File.join(folder, name, at.to_s)
    FileUtils.mkdir_p(%w[lib sig].map { File.join(root, _1) })
    File.write(File.join(root, "lib/a.rb"), "class Box\n#{slice.each_with_index.map { |(_, body), n| "  def a#{n}#{body}" }.join}end\n")
    parameters = ->(body) { (["untyped"] * body[/\A\((.*?)\)/, 1].split(", ").size.pred + ["Box"]).join(", ") }
    File.write(File.join(root, "sig/a.rbs"), "class Box\n  attr_reader name: untyped\n  def name=: #{type}\n#{slice.each_with_index.map { |(_, body), n| "  def a#{n}: (#{parameters.(body)}) -> untyped\n" }.join}end\n")
    File.write(File.join(root, "Steepfile"), "target(:lib) { signature \"sig\"; check \"lib\"; configure_code_diagnostics(Steep::Diagnostic::Ruby.all_error) }\n")
    out, = Open3.capture2e({ "BUNDLE_GEMFILE" => "#{ENV.fetch("SIGFACTORY")}/Gemfile" }, "bundle", "exec", ENV.fetch("CHECKER", "scarp"), "check", chdir: root)
    raise out unless out.match?(/problem|No type error/)

    text = File.readlines(File.join(root, "lib/a.rb"), chomp: true)
    out.scan(/^lib\/a\.rb:(\d+):(\d+): \[\w+\] (.*)$/).map { |line, column, message| [at, line, column, message.gsub(/\(\d+\)/, "(n)"), text[line.to_i - 1].strip] }
  end
  puts "#{name}: #{lines.size} lines"
  [name, lines]
end
puts "only with the generic type:", (said["generic"] - said["untyped"]).map { "  #{_1.last(2).reverse.join("   ## ")[0, 220]}" }
puts "only with untyped:", (said["untyped"] - said["generic"]).map { "  #{_1.last(2).reverse.join("   ## ")[0, 220]}" }.first(5)
