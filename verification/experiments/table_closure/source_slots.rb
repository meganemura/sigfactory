# frozen_string_literal: true

require_relative "transitions"

# A one-way reconciliation. Lexical ownership can differ from lookup and
# a shared name does not identify a particular definition.
class SourceSlots
  attr_reader :sites, :unresolved, :shapes

  def initialize
    @shapes = {}
    @sites = Hash.new { |h, k| h[k] = [] }
    @unresolved = Hash.new(0)
  end

  def visit(node, path, owner = "", eigen = false, body = false)
    case node
    when Prism::ClassNode, Prism::ModuleNode
      name = node.constant_path.slice
      owner = if name.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)
                name.start_with?("::") ? name : ("#{owner}::#{name}" if owner && !eigen)
              end
      visit(node.body, path, owner, false, false) if node.body
      return
    when Prism::SingletonClassNode
      owner = nil unless node.expression.is_a?(Prism::SelfNode) && !eigen && !body
      visit(node.body, path, owner, true, false) if node.body
      return
    when Prism::DefNode
      own = owner && !owner.empty? && !body &&
            (!node.receiver || (node.receiver.is_a?(Prism::SelfNode) && !eigen))
      singleton = eigen || !node.receiver.nil?
      if own
        shapes["m:#{owner}#{singleton ? "." : "#"}#{node.name}"] = singleton ? :singleton : (node.name == :initialize ? :constructor : :instance)
        sites["m:#{owner}#{singleton ? "." : "#"}#{node.name}"] << [path, node.location.start_line]
      else
        unresolved[:definition] += 1
      end
      node.parameters&.compact_child_nodes&.each do |param|
        unless own && param.respond_to?(:name) && param.name
          unresolved[:parameter] += 1
          next
        end
        shapes["p:#{owner}##{singleton ? "self." : ""}#{node.name}(#{param.name})"] = param.class.name.split("::").last
        sites["p:#{owner}##{singleton ? "self." : ""}#{node.name}(#{param.name})"] << [path, param.location.start_line]
      end
      body = true
      eigen = singleton
      owner = nil unless own
    when Prism::BlockNode, Prism::LambdaNode
      owner = nil
    else
      if node.class.name.start_with?("Prism::InstanceVariable")
        if body && !eigen && owner
          sites["v:#{owner}#{node.name}"] << [path, node.location.start_line]
        else
          unresolved[:field_occurrence] += 1
        end
      end
    end
    node.compact_child_nodes.each { visit(_1, path, owner, eigen, body) }
  end

  def scan(root)
    paths = Dir.glob("{app,lib,test,spec}/**/*.rb", base: root)
    raise "No Ruby files" if paths.empty?
    paths.each do |path|
      parsed = Prism.parse_file(File.join(root, path))
      raise "Incomplete parse" unless parsed.success? && !parsed.data_loc
      visit(parsed.value, path)
    end
    paths.size
  end
end

if $PROGRAM_NAME == __FILE__
  root, report = ARGV
  slots = inventory(root)
  audit = SourceSlots.new
  p files: audit.scan(root), unresolved: audit.unresolved
  missing = audit.sites.reject { |key, _| slots.key?(key) }
  p lexical: audit.sites.keys.map { _1[0] }.tally, missing: missing.keys.map { _1[0] }.tally
  p missing_shapes: missing.keys.map { audit.shapes.fetch(_1, :field) }.tally
  p repeated_definitions: audit.sites.count { |k, v| k.start_with?("m:") && v.size > 1 }
  File.open(report, File::WRONLY | File::CREAT | File::EXCL, 0600) do |file|
    file.puts JSON.generate(sites: audit.sites, missing: missing, unresolved: audit.unresolved)
  end
end
