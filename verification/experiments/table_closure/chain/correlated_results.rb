# frozen_string_literal: true

require_relative "chain_results"

module Chain
  class CorrelatedResults < ChainResults
    class Path < ExitSlice
      def initialize(body, choices)
        @choices = choices
        super(body)
      end

      # The unfiltered pass checks all return nodes before splitting.
      def check_exits(body)
        super if @choices.empty?
      end

      def walk(node,env)
        if Prism::IfNode===node || Prism::UnlessNode===node
          test = node.predicate
          if Prism::LocalVariableReadNode===test && test.depth.zero? && @choices.key?(test.name)
            yes = @choices.fetch(test.name)
            yes = !yes if Prism::UnlessNode===node
            other = Prism::IfNode===node ? node.subsequent : node.else_clause
            return flow(yes ? node.statements : other,env)
          end
        end
        super
      end
    end

    def self.candidate?(body)
      ResponseRoute.nodes(body).any? { |n| %i[if_node unless_node case_node].include?(n.type) }
    end

    def self.keys(body)
      parts = ResponseRoute.nodes(body)
      reads = parts.filter_map do |n|
        next unless Prism::IfNode===n || Prism::UnlessNode===n
        p = n.predicate
        p.name if Prism::LocalVariableReadNode===p && p.depth.zero?
      end
      writes = parts.select { |n| n.type.to_s.match?(/local_variable_.*(write|target)/) }
      reads.tally.filter_map do |name,count|
        next if count < 2
        stores = writes.select { |n| n.name == name }
        first = body.body.body.first if Prism::StatementsNode===body.body
        name if stores.empty? || (stores.one? && Prism::LocalVariableWriteNode===first &&
          first.equal?(stores.first) && reads_in(first,name).zero?)
      end
    end

    def self.reads_in(node,name)
      ResponseRoute.nodes(node).count { |n| Prism::LocalVariableReadNode===n && n.name==name }
    end

    def eligible?(id)
      super
      @targets.fetch(id,[]).any? do |_,body,_|
        next false unless self.class.candidate?(body)
        events[id] << :repeated unless self.class.keys(body).empty?
        true
      end
    end

    def required_evidence = :correlation

    def summarize(body,key,host,eigen,depth)
      throw :stop,:recursive_path if Path===@flows[body]
      return super unless depth.zero?
      names = self.class.keys(body)
      throw :stop,:no_stable_test if names.empty?
      parts = ResponseRoute.nodes(body)
      throw :stop,:complex if parts.any? { |n| %i[block_node begin_node match_write_node].include?(n.type) }
      throw :stop,:flow unless ExitSlice.analyze(body)
      names = names.first(6)
      ctx = [key,host,eigen,depth,body]
      @needs << :correlation
      events[@current] << :split
      [true,false].repeated_permutation(names.size).flat_map do |bits|
        path = catch(:unstructured) { Path.new(body,names.zip(bits).to_h) }
        throw :stop,:path unless path
        @flows[body] = path
        path.returns.flat_map do |leaf|
          case leaf
          when ExitSlice::Param then incoming(leaf.name,ctx)
          when :nil then ["nil"]
          when :unknown then throw :stop,:unknown
          else value(leaf,ctx)
          end
        end
      ensure
        @flows.delete(body)
      end.uniq
    end
  end
end
