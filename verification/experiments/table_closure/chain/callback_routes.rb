# frozen_string_literal: true

require_relative "query_callback"

module Chain
  class CallbackRoutes < QueryCallback
    def self.controller(path)
      return unless path.match?(/\A[a-z]+(?:[_\/][a-z]+)*\z/)
      "::" + path.split("/").map { |s| s.split("_").map(&:capitalize).join }.join("::") + "Controller"
    end

    def self.paths(tree)
      found = Set.new
      visit = lambda do |calls, prefix|
        calls.each do |call|
          args = call.arguments&.arguments || []
          opts = options(call)
          next unless opts
          case call.name
          when :scope
            mod = opts["module"]
            next unless args.one? && opts.keys == ["module"] && mod.is_a?(Prism::StringNode)
            visit.call(body(call), prefix + mod.unescaped + "/")
          when :resource, :resources
            next unless args.first.is_a?(Prism::SymbolNode) && args.size == (opts.empty? ? 1 : 2)
            next unless (opts.keys - %w[only except]).empty? && opts.size <= 1
            visit.call(body(call), prefix)
            next unless call.name == :resources
            owner = controller(prefix + args.first.unescaped)
            next unless owner
            actions = %w[show edit update destroy]
            unless opts.empty?
              value = opts.values.first
              list = value.is_a?(Prism::ArrayNode) ? value.elements : [value]
              next unless list.all? { _1.is_a?(Prism::SymbolNode) }
              names = list.map(&:unescaped)
              actions = opts.key?("only") ? actions & names : actions - names
            end
            actions.each { found << [owner, _1] }
          when :get
            next unless args.size == 2 && args.first.is_a?(Prism::StringNode) && opts["to"].is_a?(Prism::StringNode)
            next unless args.first.unescaped.split("/").include?(":id") && (opts.keys - %w[to constraints as]).empty?
            path, action = opts["to"].unescaped.split("#", 2)
            found << [controller(prefix + path), action] if action
          end
        end
      end
      tree.statements.body.grep(Prism::CallNode).each do |draw|
        visit.call(body(draw), "") if draw.name == :draw && draw.receiver&.slice&.end_with?(".routes")
      end
      found
    end

    def coverage(tree, routes)
      paths = CallbackRoutes.paths(routes)
      results = []
      callbacks(tree, routes) do |pair, shape, mode, actions|
        if mode == :direct && actions.is_a?(Array)
          count = actions.count { paths.include?([pair.first, _1]) }
          results << [shape, count == actions.size ? :matched : :incomplete, count]
        else
          results << [mode, actions == :all ? :all : :other, 0]
        end
      end
      { groups: results.map { _1.take(2) }.tally, matches: results.sum(&:last) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    scan = Chain::CallbackRoutes.new
    tree = Prism.parse(Input.read(root)).value
    scan.scan(tree)
    p scan.coverage(tree, Prism.parse_file(File.join(root, "config/routes.rb")).value)
  end
end
