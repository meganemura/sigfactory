# frozen_string_literal: true

require_relative "job_updates"

module VerifiedChanges
  class AssociationTargets < JobUpdates
    def self.restricted?(call)
      return false unless call.name == :has_many && !call.receiver && !call.block
      args = call.arguments&.arguments
      return false unless args&.size == 2 && args.last.is_a?(Prism::KeywordHashNode)
      pairs = args.last.elements
      return false unless pairs.one? && pairs.first.is_a?(Prism::AssocNode)
      pair = pairs.first
      pair.key.is_a?(Prism::SymbolNode) && pair.key.unescaped == "dependent" &&
        pair.value.is_a?(Prism::SymbolNode) && pair.value.unescaped == "restrict_with_exception"
    end

    def self.through(call)
      return unless call.name == :has_many && !call.receiver && !call.block
      args = call.arguments&.arguments
      return unless args&.size == 2 && args.last.is_a?(Prism::KeywordHashNode)
      opts = {}
      args.last.elements.each do |pair|
        return unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode) &&
                      pair.value.is_a?(Prism::SymbolNode) && !opts.key?(pair.key.unescaped)
        opts[pair.key.unescaped] = pair.value.unescaped
      end
      opts["through"] if opts.keys.sort == %w[dependent through] && opts["dependent"] == "restrict_with_exception"
    end

    def self.expand(edges)
      edges.map do |edge|
        next edge unless edge[:via]
        joins = edges.select { _1[:owner] == edge[:owner] && _1[:name] == edge[:via] }
        next edge unless joins.one? && joins.first[:kind] == :has_many && joins.first[:type] && !joins.first[:via]
        sources = edges.select do |e|
          e[:owner] == joins.first[:target] && [e[:name], "#{e[:name]}s"].include?(edge[:name])
        end
        next edge unless sources.one? && sources.first[:kind] == :belongs_to && sources.first[:type] &&
                         sources.first[:name] + "s" == edge[:name]
        edge.merge(target: sources.first[:target], via_target: true, path: [joins.first, sources.first])
      end
    end

    def self.index(root)
      files = Dir.glob("app/models/**/*.rb", base: root).to_h { |f| [f, File.read(File.join(root, f))] }
      schema = File.read(File.join(root, "db/schema.rb"))
      tables = Schema.tables(schema)
      nodes = Schema.model_nodes(files, true)
      models = Schema.scan(files, schema)[:models]
      edges = models.flat_map do |model|
        calls = (nodes.fetch(model[:owner]).first.last.body&.body || []).grep(Prism::CallNode)
        model[:associations].map do |edge|
          name = edge[:name]
          matching = calls.select { |c| c.location.start_line == edge[:line] && restricted?(c) &&
                                         Schema.literal(c.arguments.arguments.first) == name }
          if edge[:reason] == "unsupported options" && matching.one? && name&.match?(/\A[a-z_]\w*\z/)
            plain = Prism.parse("has_many :#{name}").value.statements.body.first
            edge = Schema.edge(model, plain, models, tables).merge(projected: true)
          end
          if edge[:reason] == "unsupported options" && edge[:kind] == :has_many && name
            routes = calls.select { _1.location.start_line == edge[:line] && Schema.literal(_1.arguments&.arguments&.first) == name }
            edge = edge.merge(via: through(routes.first)) if routes.one?
          end
          edge.merge(owner: model[:owner])
        end
      end
      expand(edges)
    end

    def self.route(edges, names, expected)
      return :unknown if names == :unknown
      first = edges.select { _1[:name] == names.first.to_s && _1[:kind] == :has_many }
      return :unknown_root unless first.one? && (first.first[:type] || first.first[:via_target])
      second = edges.select { _1[:owner] == first.first[:target] && _1[:name] == names.last.to_s && _1[:kind] == :has_many }
      return :unknown_child unless second.one? && second.first[:type]
      return :other_model unless second.first[:target] == expected.to_s
      if first.first[:via_target]
        verify_path(first.first[:path] + second, expected.to_s)
      end
      :conditional
    end

    def self.verify_path(edges, expected)
      ids = {}
      encode = ->(model) { ids[model] ||= ids.size }
      terms = edges.map do |e|
        "⟨#{encode.call(e.fetch(:owner))}, #{encode.call(e.fetch(:target))}, #{!!e[:projected]}⟩"
      end
      Constructor.verify(<<~LEAN, models: ["AssociationTarget"])
        import AssociationTarget
        open AssociationTarget
        def checked := conditional #{terms.join(' ')} #{ids.fetch(edges.first[:owner])} #{encode.call(expected)} (by decide)
      LEAN
    end

    def self.measure(root)
      edges = index(root)
      routes = []
      inventory(root) do |route, method, scope, expected|
        routes << self.route(edges, selectors(method, scope), expected) if route == :indirect
      end
      { app: File.basename(root), through_targets: edges.count { _1[:via_target] }, projected: edges.count { _1[:projected] && _1[:type] }, routes: routes }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::AssociationTargets.measure(_1) })
end
