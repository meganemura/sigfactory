# frozen_string_literal: true

require_relative "score_provenance"

module Chain
  class BasePremises < Source
    LITERAL = {string_node:"::String",interpolated_string_node:"::String",symbol_node:"::Symbol",
      integer_node:"::Integer",float_node:"::Float",true_node:"true",false_node:"false",nil_node:"nil"}.freeze

    def self.tags(node)
      case node
      when nil then Set["nil"]
      when Prism::StatementsNode then tags(node.body.last)
      when Prism::ParenthesesNode then tags(node.body)
      when Prism::ElseNode then tags(node.statements)
      when Prism::IfNode,Prism::UnlessNode
        left = tags(node.statements)
        right = tags(Prism::IfNode === node ? node.subsequent : node.else_clause)
        left | right if left && right
      when Prism::LocalVariableWriteNode,Prism::InstanceVariableWriteNode then tags(node.value)
      else
        name = LITERAL[node.type]
        Set[name] if name
      end
    end

    def syntax(root)
      scan(Prism.parse(Input.read(root)).value)
      defs.filter_map do |key,nodes|
        next unless nodes.one?
        body = nodes.first.body
        next if body && ResponseRoute.nodes(body).any? { |n| %i[return_node def_node class_node module_node singleton_class_node].include?(n.type) }
        types = BasePremises.tags(body)
        [method_id(key),types] if types
      end.to_h
    end

    def self.report(data,pairs)
      counts = Hash.new(0)
      flags = Hash.new(0)
      data.each_with_index do |row,i|
        g,ids,_,_,missing = row
        model = Minimum.new(g)
        proof = ScoreProvenance.new(row,Set.new)
        syntax = new.syntax(pairs[i].first)
        (model.close([]) & (ids - missing)).each do |id|
          queue = [id]
          seen = Set[id]
          queue.each { |key| model.inputs.fetch(key).each { |dep| queue << dep if seen.add?(dep) } }
          deps = queue.flat_map { |key| g.rows.fetch(key).flat_map(&:requires) }.to_set
          deps.each { |tag| flags[tag] += 1 }
          extra = deps - %i[body_identity lexical_self]
          status = if syntax.key?(id)
                     syntax[id] == proof.trace(id).last ? :match : :different
                   else :outside
                   end
          counts[[id[0],extra.empty?,status]] += 1
        end
      end
      p counts,flags
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::BasePremises.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs)
end
