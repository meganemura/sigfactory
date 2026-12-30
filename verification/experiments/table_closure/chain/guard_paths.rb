# frozen_string_literal: true

require_relative "correlated_results"

module Chain
  class GuardPaths < ChainResults
    attr_accessor :cohort

    def eligible?(id)
      super
      cohort.include?(id)
    end

    def required_evidence = :guard_path

    class Path < ExitSlice
      attr_reader :pruned

      def initialize(body,choices,&seed)
        @choices,@seed,@pruned = choices,seed,0
        super(body)
      end

      # Only skip exits after the unspecialized pass checked every return.
      def check_exits(body); end

      def truth(node,env)
        return false if node==:nil
        if Param===node
          return @seed.call(node.name)
        end
        return unless Prism::Node===node
        return !%i[false_node nil_node].include?(node.type) if NominalSeeds::LITERALS.key?(node.type)
        if Prism::LocalVariableReadNode===node && node.depth.zero?
          terms = env.fetch(node.name,Set[:nil])
          bits = terms.map { |v| truth(v,{}) if Param===v || v==:nil || (Prism::Node===v && NominalSeeds::LITERALS.key?(v.type)) }.uniq
          return bits.first if bits.size==1 && !bits.first.nil?
          return @choices[node.name]
        end
        if Prism::AndNode===node || Prism::OrNode===node
          left = truth(node.left,env)
          return if left.nil?
          return left if left==(Prism::OrNode===node)
          return truth(node.right,env)
        end
        nil
      end

      def walk(n,env)
        case n
        when Prism::IfNode,Prism::UnlessNode
          test = truth(n.predicate,env)
          unless test.nil?
            @pruned += 1
            other = Prism::IfNode===n ? n.subsequent : n.else_clause
            return flow(test==(Prism::IfNode===n) ? n.statements : other,env)
          end
        when Prism::AndNode,Prism::OrNode
          test = truth(n.left,env)
          unless test.nil?
            @pruned += 1
            return flow(test==(Prism::OrNode===n) ? n.left : n.right,env)
          end
        when Prism::CaseNode
          return super if n.predicate
          n.conditions.each do |arm|
            arm.conditions.each do |expr|
              test = truth(expr,env)
              return super if test.nil?
              if test
                @pruned += 1
                return flow(arm.statements,env)
              end
            end
          end
          @pruned += 1
          return flow(n.else_clause,env)
        end
        super
      end
    end

    def summarize(body,key,host,eigen,depth)
      throw :stop,:recursive_guard if Path===@flows[body]
      return super unless depth.zero?
      parts = ResponseRoute.nodes(body)
      throw :stop,:complex if parts.any? { |n| %i[block_node begin_node match_write_node case_match_node].include?(n.type) }
      baseline = ExitSlice.analyze(body)
      throw :stop,:flow unless baseline
      writes = parts.filter_map { |n| n.name if n.type.to_s.match?(/local_variable_.*(write|target)/) }.to_set
      tests = parts.flat_map do |n|
        case n
        when Prism::IfNode,Prism::UnlessNode then [n.predicate]
        when Prism::WhenNode then n.conditions
        when Prism::AndNode,Prism::OrNode then [n.left]
        else []
        end
      end
      stable = CorrelatedResults.keys(body)
      names = tests.grep(Prism::LocalVariableReadNode).map(&:name).tally.filter_map do |name,count|
        name if count>1 && (!writes.include?(name) || stable.include?(name))
      end.first(6)
      ctx = [key,host,eigen,depth,body]
      leaves = Set.new
      [true,false].repeated_permutation(names.size).each do |bits|
        path = catch(:unstructured) do
          Path.new(body,names.zip(bits).to_h) do |name|
            id = parameter_id(key,name)
            type = @model.seeds[id]
            next unless %w[true false nil ::TrueClass ::FalseClass ::NilClass ::String ::Integer ::Float ::Symbol].include?(type)
            @sources << id
            !%w[false nil ::FalseClass ::NilClass].include?(type)
          end
        end
        throw :stop,:path unless path
        leaves.merge(path.returns)
      end
      throw :stop,:unchanged if (baseline.returns-leaves).empty?
      events[@current] << :pruned
      @needs << :guard_path
      @flows[body] = baseline
      leaves.flat_map do |leaf|
        case leaf
        when ExitSlice::Param then incoming(leaf.name,ctx)
        when :nil then ["nil"]
        when :unknown then throw :stop,:unknown
        else value(leaf,ctx)
        end
      end.uniq
    ensure
      @flows.delete(body) if depth.zero?
    end
  end
end
