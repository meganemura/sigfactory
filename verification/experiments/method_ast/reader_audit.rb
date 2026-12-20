# frozen_string_literal: true

require_relative "generated_constructors"

# The two reviewed owners rely on generated attribute readers. Refuse
# reopened owners and mechanisms that may change their lookup path.
module ReaderAudit
  module_function

  READERS = { "User" => :github, "DocMethod" => :path }.freeze

  def inspect_owner(node, name, field)
    return "owner hierarchy changed" unless node.is_a?(Prism::ClassNode) &&
      node.superclass&.slice == "ActiveRecord::Base" && node.body.is_a?(Prism::StatementsNode)
    GeneratedConstructors.walk(node.body) do |stmt, path|
      if stmt.is_a?(Prism::DefNode) && !stmt.receiver && stmt.name == field
        return "instance getter at line #{stmt.location.start_line}"
      end
      next if path.any? { _1.is_a?(Prism::DefNode) }
      return "alias or undef" if stmt.is_a?(Prism::AliasMethodNode) || stmt.is_a?(Prism::UndefNode)
      next unless stmt.is_a?(Prism::CallNode)
      if %i[include prepend].include?(stmt.name)
        next if name == "DocMethod" && stmt.slice == "include ActiveRecord::CounterCache"
        return "unreviewed mixin"
      end
      return "dynamic method definition" if %i[define_method class_eval module_eval].include?(stmt.name)
      next unless %i[attr attr_reader attr_accessor alias_method alias_attribute delegate
                     attribute serialize store_accessor encrypts enum has_many has_one belongs_to].include?(stmt.name)
      keys = stmt.arguments&.arguments || []
      keys = keys.take(1) unless %i[attr attr_reader attr_accessor delegate store_accessor encrypts].include?(stmt.name)
      keys = keys.reject { _1.is_a?(Prism::KeywordHashNode) }
      unless keys.any? && keys.all? { |k| (k.is_a?(Prism::SymbolNode) || k.is_a?(Prism::StringNode)) && k.unescaped != field.to_s }
        return "possible reader macro #{stmt.name}"
      end
    end
    nil
  end

  def issues(root)
    owners = Hash.new { |h, k| h[k] = [] }
    Dir.glob("#{root}/{app,lib,config}/**/*.rb").each do |file|
      parsed = Prism.parse_file(file)
      raise SourceLookup::Unsupported, "Ruby parse failed" unless parsed.success?
      GeneratedConstructors.walk(parsed.value) do |node, path|
        next unless node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        name = GeneratedConstructors.owner(path + [node])
        owners[name] << node if READERS.key?(name)
      end
    end
    READERS.each_with_object({}) do |(name, field), out|
      nodes = owners[name]
      reason = nodes.one? ? inspect_owner(nodes.first, name, field) : "missing or reopened owner"
      out["#{name}##{field}"] = reason if reason
    end
  end
end
