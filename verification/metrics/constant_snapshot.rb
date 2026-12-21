# frozen_string_literal: true

require "prism"

module ConstantSnapshot
  module_function

  # Only direct bodies. Unknown syntax ends the supported fragment.
  def extract(source)
    parsed = Prism.parse(source)
    return unless parsed.success?

    env = {}
    copies = []
    walk = lambda do |body, scopes|
      (body&.body || []).all? do |node|
        case node
        when Prism::ModuleNode
          next false unless node.constant_path.is_a?(Prism::ConstantReadNode)

          slot = scopes.first + node.constant_path.name.to_s
          next false if env.key?(slot)

          env[slot] = slot
          walk.call(node.body, ["#{slot}::", *scopes])
        when Prism::ConstantWriteNode
          next false unless node.value.is_a?(Prism::ConstantReadNode)

          dst = scopes.first + node.name.to_s
          path = scopes.map { |scope| scope + node.value.name.to_s }
          src = path.find { |slot| env.key?(slot) }
          next false unless src

          copies << [dst, path, src, env.fetch(src)]
          env[dst] = env.fetch(src)
        else
          false
        end
      end
    end
    copies if walk.call(parsed.value.statements, [""])
  end
end

if $PROGRAM_NAME == __FILE__
  counts = Hash.new(0)
  walk = lambda do |node|
    if node.is_a?(Prism::ConstantWriteNode) && node.value.is_a?(Prism::ConstantReadNode)
      counts[:simple_copy] += 1
    elsif node.is_a?(Prism::CallNode) && %i[include prepend extend].include?(node.name)
      node.arguments&.arguments&.each { |arg| counts[arg.type] += 1 }
    end
    node.compact_child_nodes.each(&walk)
  end
  files = ARGV.flat_map { |root| Dir.glob("#{root}/{app,lib,config/initializers}/**/*.rb") }
  abort "No inputs" if files.empty?
  files.each do |file|
    source = File.binread(file)
    parsed = Prism.parse(source)
    raise file unless parsed.success?

    walk.call(parsed.value)
    counts[:supported_copy] += Array(ConstantSnapshot.extract(source)).size
  end
  p [files.size, counts]
end
