# frozen_string_literal: true

require_relative "cohort_curve"

module Chain
  class ResponseInputs < ExternalInputs
    attr_reader :sites

    def build
      @sites = {}.compare_by_identity
      super
    end

    def edge(target, kind, key, expr, requires = [])
      first = graph.rows.fetch(target, []).size
      result = super
      if expr.is_a?(Prism::CallNode)
        graph.rows.fetch(target).drop(first).each do |edge|
          sites[edge] ||= [key, expr] if edge.stop == :external_call
        end
      end
      result
    end

    OWNERS = { head: "::ActionController::Head", redirect_to: "::ActionController::Instrumentation",
               render: "::ActionController::Instrumentation" }.freeze

    def self.eligible?(call, owner)
      return false unless OWNERS.key?(call.name) && owner == [OWNERS.fetch(call.name), false, call.name.to_s]
      return false if call.block || call.safe_navigation? || (call.receiver && !call.receiver.is_a?(Prism::SelfNode))
      args = (call.arguments&.arguments || []).dup
      keywords = args.last.is_a?(Prism::KeywordHashNode) ? args.pop.elements : []
      return false unless keywords.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) }
      pairs = keywords.to_h { |entry| [entry.key.unescaped, entry.value] }
      return false if pairs.size != keywords.size || args.size > 1
      literal = ->(x) { x.is_a?(Prism::SymbolNode) || x.is_a?(Prism::IntegerNode) }
      return false if pairs.key?("status") && !literal.call(pairs["status"])
      case call.name
      when :head
        args.one? && literal.call(args.first)
      when :redirect_to
        args.one? && [Prism::CallNode, Prism::StringNode, Prism::InterpolatedStringNode].include?(args.first.class)
      when :render
        return false if args.one? && ![Prism::SymbolNode, Prism::StringNode].include?(args.first.class)
        return false unless (pairs.keys - %w[action template partial layout status formats content_type locals location plain html body]).empty?
        pairs.slice("plain", "html", "body").values.all? { |v| [Prism::StringNode, Prism::InterpolatedStringNode].include?(v.class) }
      end
    end

    def self.read(root, project)
      load(root, project) do |scan, modules, graph, missing, ids, mapping|
        approved = {}.compare_by_identity
        mapping.each do |edge, (kind, owner, *)|
          key, call = scan.sites.fetch(edge)
          next if key[1] || kind != :gem || !eligible?(call, owner)
          next unless modules.dig(key.first.delete_prefix("::"), "objects")&.include?("ActionController::Metal")
          approved[edge] = call.name
        end
        [graph, missing, ids, mapping, approved]
      end
    end

    def self.grant(run, names)
      g, missing, ids, mapping, approved = run
      copy = Graph.new
      g.rows.each do |id, edges|
        copy.rows[id] = edges.map do |e|
          next e unless names.include?(approved[e])
          e.with(stop: nil, literal: :available, requires: e.requires + %i[response_contract dispatch applicable_overload])
        end
      end
      [copy, missing, ids, mapping]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::ResponseInputs.read(*_1) }
  warn runs.flat_map { _1.last.values }.tally.inspect
  Chain::CohortCurve.measure(runs.map { Chain::ResponseInputs.grant(_1, Chain::ResponseInputs::OWNERS.keys) }, pairs.map(&:last))
end
