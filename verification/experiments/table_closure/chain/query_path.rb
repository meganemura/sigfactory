# frozen_string_literal: true

require_relative "query_cardinality"

module Chain
  class QueryPath < QueryCardinality
    def self.options(node)
      opts = node.arguments&.arguments&.last
      return {} unless opts.is_a?(Prism::KeywordHashNode)
      result = {}
      opts.elements.each do |pair|
        return unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode)
        name = pair.key.unescaped
        return if result.key?(name)
        result[name] = pair.value
      end
      result
    end

    def self.body(node)
      block = node.block
      return [] unless block.is_a?(Prism::BlockNode) && block.body.is_a?(Prism::StatementsNode)
      block.body.body.grep(Prism::CallNode).reject(&:receiver)
    end

    def self.members(tree)
      result = {}
      tree.statements.body.grep(Prism::CallNode).each do |draw|
        next unless draw.name == :draw && draw.receiver&.slice&.end_with?(".routes")
        calls = body(draw)
        scoped = calls.select do |n|
          opts = options(n)
          n.name == :scope && n.arguments&.arguments&.one? && opts && !opts.empty? &&
            (opts.keys - %w[format constraints]).empty?
        end
        (calls + scoped.flat_map { body(_1) }).each do |n|
          next unless n.name == :resources
          args = n.arguments&.arguments
          opts = options(n)
          next unless args&.size == 2 && args.first.is_a?(Prism::SymbolNode) && opts &&
                      (opts.keys - %w[only constraints]).empty?
          name = args.first.unescaped
          next unless name.match?(/\A[a-z]+(?:_[a-z]+)*\z/)
          owner = "::#{name.split("_").map(&:capitalize).join}Controller"
          only = opts["only"]
          next unless only.is_a?(Prism::ArrayNode) && only.elements.all? { _1.is_a?(Prism::SymbolNode) }
          (only.elements.map(&:unescaped) & %w[show edit update destroy]).each { result[[owner, _1]] = :standard }
          body(n).select { _1.name == :member && !_1.arguments }.each do |member|
            body(member).each do |verb|
              action = verb.arguments&.arguments
              next unless %i[get post put patch delete].include?(verb.name) && action&.one? && action.first.is_a?(Prism::SymbolNode)
              result[[owner, action.first.unescaped]] = :custom
            end
          end
        end
      end
      result
    end

    def path_shapes(routes)
      paths = QueryPath.members(routes)
      defs.flat_map do |key, bodies|
        next [] if key[1] || !bodies.one?
        ResponseRoute.nodes(bodies.first).grep(Prism::InstanceVariableWriteNode).filter_map do |write|
          next unless QueryCardinality.shape(write.value) == :parameter
          arg = write.value.arguments.arguments.first
          next :fallback if arg.is_a?(Prism::OrNode)
          next :nested_key unless arg.arguments.arguments.first.unescaped == "id"
          paths.fetch([key.first, key.last], :unlinked)
        end
      end.tally
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    scan = Chain::QueryPath.new
    scan.scan(Prism.parse(Input.read(root)).value)
    p scan.path_shapes(Prism.parse_file(File.join(root, "config/routes.rb")).value)
  end
end
