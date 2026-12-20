# frozen_string_literal: true

require_relative "fields"

# A closed snapshot experiment for the two reviewed CodeTriage owners.
module Lifetime
  module_function

  TARGETS = { "GitBranchnameGenerator" => %i[@username @doc_path],
              "GithubUrlFromBasePathLine" => %i[@line] }.freeze
  DYNAMIC = %i[instance_variable_set remove_instance_variable instance_eval instance_exec
               class_eval class_exec module_eval module_exec eval define_method define_singleton_method
               send __send__ public_send].freeze
  SIMPLE = %i[statements_node arguments_node interpolated_string_node embedded_statements_node
              string_node regular_expression_node constant_read_node].freeze
  class Unsupported < StandardError; end

  def audit_call(node)
    args = node.arguments&.arguments || []
    key = args.first
    if DYNAMIC.include?(node.name)
      # The snapshot uses literal sends for unrelated operations.
      return if %i[send __send__ public_send].include?(node.name) &&
                key.is_a?(Prism::SymbolNode) && %w[remove_const api_path].include?(key.unescaped)
      raise Unsupported, "unresolved reflection: #{node.name}"
    end
    return unless %i[attr attr_writer attr_accessor].include?(node.name)
    args.each do |arg|
      unless arg.is_a?(Prism::SymbolNode) || arg.is_a?(Prism::StringNode)
        raise Unsupported, "dynamic accessor"
      end
      raise Unsupported, "possible writer" if TARGETS.values.flatten.include?(:"@#{arg.unescaped}")
    end
  end

  def scan(root)
    owners = {}
    writes = []
    files = Dir.glob("#{root}/{app,lib,config}/**/*.rb")
    files.each do |file|
      parsed = Prism.parse_file(file)
      raise Unsupported, "parse error" unless parsed.success?
      GeneratedConstructors.walk(parsed.value) do |node, path|
        audit_call(node) if node.is_a?(Prism::CallNode)
        if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
          name = GeneratedConstructors.owner(path + [node])
          if node.is_a?(Prism::ClassNode) && TARGETS.key?(node.superclass&.slice&.delete_prefix("::"))
            raise Unsupported, "subclass"
          end
          next unless TARGETS.key?(name)
          unless path.size == 2 && node.is_a?(Prism::ClassNode) && !node.superclass && !owners.key?(name)
            raise Unsupported, "unsupported owner"
          end
          owners[name] = node
        end
        next unless node.type.to_s.start_with?("instance_variable_") && !node.is_a?(Prism::InstanceVariableReadNode)
        next unless TARGETS.values.flatten.include?(node.name)
        owner = GeneratedConstructors.owner(path)
        method = path.grep(Prism::DefNode).last
        separate = owner == "DocMethodsController" && method&.name == :show && node.name == :@username
        unless separate || TARGETS.fetch(owner, []).include?(node.name)
          raise Unsupported, "unreviewed receiver"
        end
        writes << [owner, method&.name, node.name, file.delete_prefix("#{root}/"), node.location.start_line]
      end
    end
    raise Unsupported, "missing target" unless owners.keys.sort == TARGETS.keys.sort
    [owners, { files: files.length, writes: writes }]
  end

  def accesses(methods, ids)
    sites = []
    methods.each do |method|
      raise Unsupported, "parameters" if method.parameters || !method.body
      GeneratedConstructors.walk(method.body) do |node, _|
        next if SIMPLE.include?(node.type)
        case node
        when Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode
          index = ids.index(node.name) || ids.push(node.name).length - 1
          kind = node.is_a?(Prism::InstanceVariableReadNode) ? "read" : "write"
          sites << ".#{kind} #{index}"
        when Prism::CallNode
          next if node.name == :gsub && node.receiver.is_a?(Prism::InterpolatedStringNode)
          next if node.name == :join && node.receiver&.slice == "File"
          raise Unsupported, "unreviewed call"
        else
          raise Unsupported, "unreviewed node #{node.type}"
        end
      end
    end
    sites
  end

  def certificate(root)
    owners, audit = scan(root)
    sigs = GeneratedConstructors.signatures(root)
    proofs = []
    rows = []
    certificates = []
    ids = {}
    owners.each do |name, node|
      methods = node.body.body
      unless methods.all? { |m| m.is_a?(Prism::DefNode) && !m.receiver }
        raise Unsupported, "class macro or nested declaration"
      end
      init, others = methods.partition { _1.name == :initialize }
      raise Unsupported, "ambiguous initializer" unless init.one?
      Fields.collect(name, init.first, sigs[name], proofs, rows) do |id, row, destinations|
        next unless TARGETS.fetch(name).include?(row[:field])
        sites = accesses(others, destinations.dup)
        certificates << <<~LEAN
          def stable#{id} := Lifetime.stable (sites := [#{sites.join(', ')}]) field#{id} (by decide)
          #print axioms stable#{id}
        LEAN
        ids[[name, row[:field]]] = [id, row[:argument]]
        row[:lifetime] = :conditional
      end
    end
    result = audit.merge(checked: certificates.length, fields: rows.select { _1[:lifetime] })
    [result, "open Fields\n" + proofs.join + certificates.join, owners, sigs, ids]
  end

  def report(root)
    result, src = certificate(root)
    if result[:checked].positive?
      Constructor.verify("import Lifetime\n" + src, models: Constructor::MODELS + %w[Fields Lifetime])
    end
    result
  end
end

puts JSON.pretty_generate(Lifetime.report(ARGV.fetch(0))) if $PROGRAM_NAME == __FILE__
