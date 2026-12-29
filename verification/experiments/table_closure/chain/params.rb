# frozen_string_literal: true

require_relative "permit"

module Chain
  class Params < Permit
    STRONG = "ActionController::StrongParameters"

    def build
      @entries = []
      super
    end

    def edge(target, kind, key, expr, requires = [])
      count = sites.size
      result = super
      if expr.is_a?(Prism::CallNode) && expr.name == :permit && sites.size == count + 1 && sites.last[2].zero?
        input = graph.rows.fetch(target).last.source
        path = @paths.fetch(input).last
        args = expr.receiver.arguments&.arguments if path == :required
        literal = args && args.one? && [Prism::SymbolNode, Prism::StringNode].include?(args.first.class)
        @entries << [input, key, path, !!literal]
      end
      result
    end

    def self.writes(tree)
      ResponseRoute.nodes(tree).filter_map do |node|
        if node.is_a?(Prism::CallNode) && node.name == :params=
          :setter
        elsif node.is_a?(Prism::DefNode) && [:params, :params=].include?(node.name)
          :override
        elsif node.class.name.start_with?("Prism::InstanceVariable") &&
              !node.is_a?(Prism::InstanceVariableReadNode) && node.name == :@_params
          :store
        elsif (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) &&
              %w[params= @_params].include?(node.unescaped)
          :indirect_marker
        end
      end.tally
    end

    def first(modules, receiver, name)
      modules.dig(receiver, "objects")&.each do |ancestor|
        entries = modules.dig(ancestor, "methods")
        return unless entries
        return ancestor if entries.key?(name)
      end
      nil
    end

    def paths(modules)
      used = Unions.new(self).rows.values.reduce(Set.new) { |set, (keys, _)| set | keys }
      entries = @entries.select { |id, _, _, _| used.include?(id) }
      pairs = entries.map do |_, (owner, singleton, _), path, literal|
        next :other if path == :other
        next :singleton if singleton
        klass = owner.delete_prefix("::")
        next :not_class unless modules.dig(klass, "class")
        next :reader unless first(modules, klass, "params") == STRONG
        next :writer unless first(modules, klass, "params=") == STRONG
        path == :required ? (literal ? :literal : :complex) : :direct
      end
      { sites: pairs.tally, owner_count: entries.map { _1[1].first }.uniq.size,
        helpers: %w[require [] convert_hashes_to_parameters convert_value_to_parameters].to_h do |name|
          [name, first(modules, OWNER, name) == OWNER]
        end }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  tree = Prism.parse(Input.read(root)).value
  scan = Chain::Params.new(:origin).initialize_mode([:branch, :short_circuit])
  scan.scan(tree)
  scan.build
  modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p writes: Chain::Params.writes(tree), paths: scan.paths(modules)
end
