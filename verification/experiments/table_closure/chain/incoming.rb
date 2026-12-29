# frozen_string_literal: true

require_relative "profile_check"

module Chain
  class Incoming
    def initialize(scan, root)
      @defs = {}
      scan.defs.each do |key, bodies|
        next unless bodies.one?
        params = bodies.first.parameters
        params&.compact_child_nodes&.each do |param|
          next unless param.respond_to?(:name) && param.name
          @defs[scan.parameter_id(key, param.name)] = [key.last, params, param]
        end
      end
      @files = Dir.glob("#{root}/app/**/*.rb").reject { _1.include?("/vendor/") }.to_h do |path|
        [path.delete_prefix("#{root}/"), path]
      end
      @calls = {}
      @parents = {}
    end

    def local(node)
      current = node
      depth = node.depth
      while (parent = @parents[current])
        current = parent
        next unless [Prism::BlockNode, Prism::LambdaNode, Prism::DefNode].any? { current.is_a?(_1) }
        if depth.positive?
          depth -= 1
          next
        end
        writes = ResponseRoute.nodes(current).select do |part|
          part.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) && part.name == node.name
        end
        yield current, writes if block_given?
        unless writes.empty?
          return :multiple_writes unless writes.one?
          return :assignment if writes.first.is_a?(Prism::LocalVariableWriteNode) &&
                                writes.first.location.end_offset <= node.location.start_offset
          return :other_write
        end
        params = current.parameters
        params = params.parameters if params.is_a?(Prism::BlockParametersNode)
        if params.is_a?(Prism::ParametersNode) && params.compact_child_nodes.any? { _1.respond_to?(:name) && _1.name == node.name }
          return current.is_a?(Prism::DefNode) ? :method_input : :block_input
        end
        return :unclassified
      end
      :unclassified
    end

    def calls_in(file)
      nodes = ResponseRoute.nodes(Prism.parse_file(@files.fetch(file)).value)
      nodes.each { |node| node.compact_child_nodes.each { @parents[_1] = node } }
      nodes.grep(Prism::CallNode)
    end

    def resolve(id, file, line)
      return :definition unless @defs.key?(id)
      return :file unless @files.key?(file)
      method, params, param = @defs.fetch(id)
      calls = @calls[file] ||= calls_in(file)
      candidates = calls.select do |call|
        (call.name.to_s == method || (method == "initialize" && call.name == :new)) &&
          line.between?(call.location.start_line, call.location.end_line)
      end
      return :no_call if candidates.empty?
      return :ambiguous unless candidates.one?
      call = candidates.first
      args = call.arguments&.arguments || []
      return :forwarded if args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
      if params.requireds.include?(param)
        arg = args[params.requireds.index(param)]
        return :shape unless arg && !arg.is_a?(Prism::KeywordHashNode)
        return arg
      end
      if params.keywords.include?(param) && args.last.is_a?(Prism::KeywordHashNode)
        entries = args.last.elements
        return :shape unless entries.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) }
        hits = entries.select { _1.key.unescaped == param.name.to_s }
        return hits.first.value if hits.one?
      end
      :shape
    end

    def report(profiles, project)
      reference = inventory(project)
      data = Slots.without_db(JSON.parse(File.read(File.join(project, ".sigfactory/results.json"))), project)
      rows = %w[methods parameters variables].flat_map { data.fetch(_1) }
      reasons = Slots.slots(data).zip(rows).to_h { |slot, row| [Slots.id(slot), row["reason"]] }
      found = profiles.filter_map do |id, (category, _, calls)|
        next unless [:only_send, :mixed].include?(category) && reference.dig(id, 0) == :untyped
        match = reasons[id].to_s.match(%r{\Athe value passed at (app/[^:]+):(\d+)})
        next unless match
        expr = resolve(id, match[1], match[2].to_i)
        yield expr, id, calls if block_given?
        kind = case expr
               when Symbol then expr
               when Prism::LocalVariableReadNode then local(expr)
               when Prism::CallNode
                 expr.receiver ? :explicit : :implicit
               else expr.type
               end
        [kind, category == :only_send && calls.all? { _1.last.zero? }]
      end
      { sources: found.map(&:first).tally, simple: found.select(&:last).map(&:first).tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  scan = Chain::Requirements.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(root)).value)
  scan.build
  p Chain::Incoming.new(scan, root).report(scan.profiles, project)
end
