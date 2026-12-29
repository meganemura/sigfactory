# frozen_string_literal: true

require_relative "query_path"

module Chain
  class QueryCallback < QueryPath
    def self.filter(call)
      opts = options(call)
      return :unknown unless opts && !call.block
      args = call.arguments.arguments.dup
      args.pop if args.last.is_a?(Prism::KeywordHashNode)
      return :unknown unless args.all? { _1.is_a?(Prism::SymbolNode) }
      return :all if opts.empty?
      return :unknown unless opts.keys == ["only"]
      value = opts["only"]
      actions = value.is_a?(Prism::ArrayNode) ? value.elements : [value]
      return :unknown if actions.empty? || !actions.all? { _1.is_a?(Prism::SymbolNode) }
      actions.map(&:unescaped).uniq
    end

    def self.registrations(tree)
      records = Hash.new { |h, k| h[k] = [] }
      visit = lambda do |statements, owner, mode|
        next unless statements.is_a?(Prism::StatementsNode)
        statements.body.each do |node|
          case node
          when Prism::ClassNode, Prism::ModuleNode
            name = node.constant_path.slice
            visit.call(node.body, name.start_with?("::") ? name : "#{owner}::#{name}", :direct)
          when Prism::CallNode
            next if node.receiver || !owner
            if node.name == :included && node.block.is_a?(Prism::BlockNode)
              visit.call(node.block.body, owner, :included)
            elsif node.name == :before_action && node.arguments
              node.arguments.arguments.grep(Prism::SymbolNode).each do |arg|
                records[[owner, arg.unescaped]] << [mode, filter(node)]
              end
            end
          end
        end
      end
      visit.call(tree.statements, nil, nil)
      records
    end

    def callbacks(tree, routes)
      paths = QueryPath.members(routes)
      registrations = QueryCallback.registrations(tree)
      rows = []
      defs.each do |key, bodies|
        next if key[1] || !bodies.one?
        pair = [key.first, key.last]
        ResponseRoute.nodes(bodies.first).grep(Prism::InstanceVariableWriteNode).each do |write|
          next unless QueryCardinality.shape(write.value) == :parameter
          arg = write.value.arguments.arguments.first
          shape = if arg.is_a?(Prism::OrNode)
                    :fallback
                  elsif arg.arguments.arguments.first.unescaped == "id"
                    :id
                  else
                    :nested
                  end
          next if shape == :id && paths.key?(pair)
          entries = registrations[pair]
          mode, actions = entries.one? ? entries.first : [:unlinked, :unknown]
          yield pair, shape, mode, actions, arg if block_given?
          rows << [shape, mode, actions.is_a?(Array) ? :only : actions]
        end
      end
      rows.tally
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    scan = Chain::QueryCallback.new
    tree = Prism.parse(Input.read(root)).value
    scan.scan(tree)
    p scan.callbacks(tree, Prism.parse_file(File.join(root, "config/routes.rb")).value)
  end
end
