# frozen_string_literal: true

require "json"
require "prism"
require "rbs"

# Check a boot snapshot of definitions, never any observed return values.
# The snapshot cannot discharge replacement or mutation after the snapshot.
class BodyAudit
  def initialize(root)
    @definitions = Hash.new { |h, k| h[k] = [] }
    Dir.glob("app/**/*.rb", base: root).sort.each do |file|
      parsed = Prism.parse_file(File.join(root, file))
      raise "Incomplete source" if !parsed.success? || parsed.data_loc

      collect(parsed.value, file, nil)
    end
    path = File.join(root, ".sigfactory/cache/lookup-5.json")
    @modules = JSON.parse(File.read(path)).fetch("modules")
  end

  def collect(node, file, outer)
    case node
    when Prism::ClassNode, Prism::ModuleNode
      raw = node.constant_path.slice
      outer = raw.start_with?("::") ? raw.delete_prefix("::") : [outer, raw].compact.join("::")
    when Prism::DefNode
      @definitions[[outer, node.name.to_s]] << [file, node.location.start_line] unless node.receiver
    when Prism::SingletonClassNode
      return
    end
    node.compact_child_nodes.each { collect(_1, file, outer) }
  end

  def status(owner, name)
    defs = @definitions.fetch([owner, name], [])
    return :ambiguous unless defs.one?

    mod = @modules[owner]
    return :unloaded unless mod
    return :not_class unless mod.fetch("class")

    front = mod.fetch("objects").find { @modules.dig(_1, "methods")&.key?(name) }
    return :no_definition unless front
    return :displaced unless front == owner

    place = mod.fetch("methods").fetch(name)
    return :no_source unless place.is_a?(Array)

    file, line = defs.first
    return :different unless place[0].end_with?("/#{file}") && place[1] == line && place[2] == name

    :matched
  end
end

if $PROGRAM_NAME == __FILE__
  root, file = ARGV
  audit = BodyAudit.new(root)
  puts RBS::Parser.parse_signature(File.read(file)).last.flat_map { |decl|
    decl.members.map { audit.status(decl.name.to_s, _1.name.to_s) }
  }.tally
end
