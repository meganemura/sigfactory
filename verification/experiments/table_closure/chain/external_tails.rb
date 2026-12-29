# frozen_string_literal: true

require_relative "missing_anchors"
require_relative "pinned_dispatch"
require_relative "origin_limits"

module Chain
  class ExternalTails < PinnedDispatch
    def self.tail(node)
      return :empty unless node.body
      return :control unless Prism::StatementsNode === node.body
      return :early if ResponseRoute.nodes(node.body).any? { |part| Prism::ReturnNode === part }
      last = node.body.body.last
      return :literal if AllocationPool::LITERALS.key?(last.type)
      case last
      when Prism::CallNode then :send
      when Prism::IfNode,Prism::UnlessNode,Prism::CaseNode,Prism::OrNode,Prism::AndNode then :branch
      when Prism::LocalVariableReadNode then :local
      when Prism::InstanceVariableReadNode,Prism::InstanceVariableOrWriteNode then :field
      when Prism::SelfNode then :self
      else :other
      end
    end

    def classify(token)
      owner = JSON.parse(token.delete_prefix("external:")).first
      name,singleton,method = owner
      info = @modules.dig(name.delete_prefix("::"),singleton ? "own" : "methods",method)
      return :opaque unless Array === info && String === info.first
      node = body(owner,info)
      return ExternalTails.tail(node) if node
      origin = OriginLimits.kind(token,@modules)
      OriginLimits::GENERATED.include?(origin) ? :generated : origin == :application ? :application : :unmatched
    end

    def groups(row)
      graph,_,extra = row
      MissingAnchors.new(row).classify.filter_map do |id,kind|
        next unless kind == :root
        edges = graph.rows.fetch(id,[]).reject { |e| e.kind == :gate }
        next if edges.empty? || !edges.all? { |e| extra.include?(e.source) && !e.requires.include?(:free_result) }
        tokens = edges.map(&:source).uniq
        shapes = tokens.map { |key| classify(key) }.uniq
        [id,[shapes.one? ? shapes.first : :mixed,tokens]]
      end.to_h
    end

    def self.report(data,pairs)
      groups = pairs.map.with_index { |pair,i| new(*pair).groups(data[i]) }
      base,followers = PaidLimits.measure(data,nil)
      known = base | followers
      rows = groups.flat_map.with_index { |group,i| group.map { |id,(kind,_)| [kind,known.include?([i,id])] } }
      p rows.size,rows.map(&:first).tally,rows.reject(&:last).map(&:first).tally
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::ExternalTails.report(data,pairs)
end
