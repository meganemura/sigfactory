# frozen_string_literal: true

require "action_controller"
require_relative "route_family"

module VerifiedChanges
  class ResourceProjection < RouteFamily
    # Replay only literal DSL data. Dropped subtrees make this a lower
    # bound on routes seen, never an authoritative dispatch snapshot.
    def self.word(node)
      return unless node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
      node.unescaped if /\A[a-z][a-z0-9_]*\z/.match?(node.unescaped)
    end

    def self.declaration(node)
      return unless node.is_a?(Prism::CallNode) && !node.receiver && %i[resources resource scope].include?(node.name)
      args = (node.arguments&.arguments || []).dup
      opts = {}
      if args.last.is_a?(Prism::KeywordHashNode)
        args.pop.elements.each do |pair|
          return unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode)
          k = word(pair.key)&.to_sym
          return if opts.key?(k)
          if node.name == :scope && k == :defaults
            return unless pair.value.is_a?(Prism::HashNode)
            opts[k] = {}
            pair.value.elements.each do |entry|
              return unless entry.is_a?(Prism::AssocNode) && entry.key.is_a?(Prism::SymbolNode) &&
                            entry.value.is_a?(Prism::StringNode) && word(entry.value)
              name = word(entry.key)
              return unless name&.end_with?("_id") && !opts[k].key?(name.to_sym)
              opts[k][name.to_sym] = word(entry.value)
            end
          elsif k == :module
            return unless word(pair.value)
            opts[k] = word(pair.value)
          else
            return unless node.name != :scope && %i[only except].include?(k) && (opts.keys & %i[only except]).empty?
            list = pair.value.is_a?(Prism::ArrayNode) ? pair.value.elements : [pair.value]
            opts[k] = list.map { word(_1) || (return) }
          end
        end
      end
      if node.name == :scope
        return unless args.empty? && !opts.empty?
        [node.name, [], opts]
      elsif args.one? && (name = word(args.first))
        [node.name, [name.to_sym], opts]
      end
    end

    def self.expand(mapper, body)
      return unless body.is_a?(Prism::StatementsNode)
      body.body.each do |node|
        decl = declaration(node)
        next unless decl
        op, args, opts = decl
        mapper.public_send(op, *args, **opts) do
          ResourceProjection.expand(mapper, node.block.body) if node.block.is_a?(Prism::BlockNode)
        end
      end
    end

    def self.routes(source)
      parsed = Prism.parse(source)
      raise Unknown unless parsed.success?
      set = ActionDispatch::Routing::RouteSet.new
      parsed.value.statements.body.grep(Prism::CallNode).each do |node|
        next unless node.name == :draw && node.receiver&.slice == "Rails.application.routes" &&
                    node.block.is_a?(Prism::BlockNode)
        set.draw { ResourceProjection.expand(self, node.block.body) }
      end
      set.routes
    end

    def self.check_groups(groups)
      return [] if groups.empty?
      code = +"import ResourceProjection\nopen ResourceProjection RouteCapture\n"
      results = groups.each_with_index.map do |group, i|
        families = group.map { |ps| "[" + ps.map { { scalar: ".scalar", other: ".other" }.fetch(_1) }.join(", ") + "]" }
        ok = group.any? && group.all? { _1.any? && _1.all?(:scalar) }
        code << "def rule#{i} := criterion [#{families.join(', ')}]\n"
        code << "example : covers [#{families.join(', ')}] = #{ok} := by decide\n"
        ok
      end
      Constructor.verify(code, models: ReaderContracts::MODELS + %w[CallbackRoot FinderCallback RouteCapture RouteFamily ResourceProjection])
      results
    end

    def self.each_request(root)
      measure(root) do |m, klass|
        k = key(m)
        next unless k
        controller = klass.constant_path.slice.delete_suffix("Controller").underscore
        hooks = klass.body.body.grep(Prism::CallNode).filter_map { rule(_1) }.select { _1.first == m.name.to_s }
        filter, names = hooks.one? && hooks.first.last
        yield controller, k, filter, names
      end
    end

    def self.inventory(root)
      snapshot = routes(File.read(File.join(root, "config/routes.rb")))
      groups = []
      each_request(root) do |controller, k, filter, names|
        actions = case filter
                  when :only then names
                  when :all then snapshot.filter_map { |r| r.defaults[:action] if r.defaults[:controller] == controller }
                  else []
                  end
        groups << actions.uniq.map { paths(snapshot, controller, _1, k) }
      end
      { app: File.basename(root), reads: groups.size, projected: check_groups(groups).count(true),
        actions: groups.flatten(1).size, missing: groups.flatten(1).count(&:empty?), empty: groups.count(&:empty?) }
    end
  end
end

puts JSON.pretty_generate(ARGV.map { VerifiedChanges::ResourceProjection.inventory(_1) }) if $PROGRAM_NAME == __FILE__
