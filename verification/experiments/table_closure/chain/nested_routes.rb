# frozen_string_literal: true

require_relative "callback_routes"

module Chain
  class NestedRoutes < CallbackRoutes
    def self.walk(calls, prefix, keys, paths)
      calls.each do |call|
        args = call.arguments&.arguments || []
        opts = options(call)
        next unless opts
        mod = opts["module"]
        next if mod && ![Prism::StringNode, Prism::SymbolNode].any? { mod.is_a?(_1) }
        scope = mod ? "#{prefix}#{mod.unescaped}/" : prefix
        if call.name == :scope
          next unless args.one? && (opts.keys - %w[module defaults]).empty? && !opts.empty?
          defaults = opts["defaults"]
          if defaults
            next unless defaults.is_a?(Prism::HashNode) && defaults.elements.all? do |pair|
              pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode) && pair.value.is_a?(Prism::StringNode)
            end
          end
          walk(body(call), scope, keys, paths)
          next
        end
        next unless %i[resource resources].include?(call.name) && args.first.is_a?(Prism::SymbolNode)
        next unless args.size == (opts.empty? ? 1 : 2) && (opts.keys - %w[module only except]).empty?
        next if opts.key?("only") && opts.key?("except")
        name = args.first.unescaped
        many = call.name == :resources
        next unless name.match?(/\A[a-z]+(?:_[a-z]+)*\z/)
        next if many ? !name.end_with?("s") || name.end_with?("ies", "ss") : name.end_with?("s")
        owner = controller(scope + (many ? name : "#{name}s"))
        next unless owner
        actions = %w[new create show edit update destroy]
        actions << "index" if many
        if (filter = opts["only"] || opts["except"])
          list = filter.is_a?(Prism::ArrayNode) ? filter.elements : [filter]
          next unless list.all? { _1.is_a?(Prism::SymbolNode) }
          names = list.map(&:unescaped)
          actions = opts["only"] ? actions & names : actions - names
        end
        actions.each do |action|
          member = many && %w[show edit update destroy].include?(action)
          paths[[owner, action]] << (member ? keys + ["id"] : keys)
        end
        walk(body(call), scope, many ? keys + ["#{name.delete_suffix("s")}_id"] : keys, paths)
      end
    end

    def self.index(routes)
      paths = Hash.new { |h, k| h[k] = [] }
      routes.statements.body.grep(Prism::CallNode).each do |draw|
        walk(body(draw), "", [], paths) if draw.name == :draw && draw.receiver&.slice&.end_with?(".routes")
      end
      paths
    end

    def nested(tree, routes)
      paths = NestedRoutes.index(routes)
      rows = []
      callbacks(tree, routes) do |pair, shape, mode, actions, arg|
        next unless mode == :direct && actions == :all && shape != :fallback
        key = arg.arguments.arguments.first.unescaped
        matching = paths.select { |(owner, action), _| owner == pair.first && defs.key?([owner, false, action]) }
        covered = matching.count { |_, alternatives| alternatives.all? { _1.include?(key) } }
        rows << [shape, matching.size, covered]
      end
      { callbacks: rows.size, actions: rows.sum { _1[1] }, supported: rows.sum(&:last),
        complete: rows.filter_map { |shape, n, ok| shape if n.positive? && n == ok }.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    scan = Chain::NestedRoutes.new
    tree = Prism.parse(Input.read(root)).value
    scan.scan(tree)
    p scan.nested(tree, Prism.parse_file(File.join(root, "config/routes.rb")).value)
  end
end
