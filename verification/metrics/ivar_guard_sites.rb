# frozen_string_literal: true

require "prism"
require "json"

# Only recognizes a direct call as the first expression after a truthy test.
# Nested argument evaluation, callbacks and non-local effects are not inferred.
module IvarGuardSites
  def self.inspect_source(source, names)
    parsed = Prism.parse(source)
    raise "parse failed" unless parsed.success?
    result = {}
    walk = lambda do |node, guard|
      slot = ->(expr) { expr.name if expr.is_a?(Prism::InstanceVariableReadNode) }
      if node.is_a?(Prism::CallNode) && names.include?(slot.call(node.receiver))
        key = [node.location.start_line, node.location.start_column, node.name.to_s]
        raise "ambiguous call" if result.key?(key)
        result[key] = if node.safe_navigation?
                        :safe_navigation
                      elsif guard == node.receiver.name
                        :immediate
                      else
                        :unknown
                      end
      end
      node.compact_child_nodes.each do |child|
        fact = case node
               when Prism::IfNode
                 slot.call(node.predicate) if child.equal?(node.statements)
               when Prism::AndNode
                 slot.call(node.left) if child.equal?(node.right)
               when Prism::StatementsNode
                 guard if child.equal?(node.body.first)
               end
        walk.call(child, fact)
      end
    end
    walk.call(parsed.value, nil)
    result
  end
end

if $PROGRAM_NAME == __FILE__
  root = ARGV.fetch(0)
  names = ARGV.drop(1).map(&:to_sym)
  raise "provide ivar names" if names.empty?
  Dir.glob("app/controllers/**/*.rb", base: root).each do |path|
    sites = IvarGuardSites.inspect_source(File.binread(File.join(root, path)), names)
    sites.each { |key, kind| puts JSON.generate([path, *key, kind]) }
  end
end
