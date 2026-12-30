# frozen_string_literal: true

require_relative "chain_results"

module Chain
  class BranchResults < ChainResults
    KINDS = %i[if_node unless_node case_node and_node or_node].freeze
    Test = Data.define(:subject,:condition,:positive)

    def eligible?(id)
      super
      @targets.fetch(id,[]).any? { |_,d,_| ResponseRoute.nodes(d).any? { |n| KINDS.include?(n.type) } }
    end

    def required_evidence = :branch_fact

    module Transfer
      def condition(expr,positive)
        if Prism::LocalVariableReadNode===expr
          Test.new(expr,:truth,positive)
        elsif Prism::CallNode===expr && expr.name==:nil? && !expr.arguments && !expr.block &&
            !expr.safe_navigation? && Prism::LocalVariableReadNode===expr.receiver
          Test.new(expr.receiver,:nil_test,positive)
        end
      end

      def annotate(node,env,readers)
        return if !node || Prism::BlockNode===node
        case node
        when Prism::StatementsNode
          node.body.each do |child|
            annotate(child,env,readers)
            next unless Prism::IfNode===child || Prism::UnlessNode===child
            other = Prism::IfNode===child ? child.subsequent : child.else_clause
            next if other || !child.statements || !(Prism::ReturnNode===child.statements.body.last)
            env = env + [condition(child.predicate,Prism::UnlessNode===child)].compact
          end
        when Prism::IfNode,Prism::UnlessNode
          yes = Prism::IfNode===node
          annotate(node.statements,env+[condition(node.predicate,yes)].compact,readers)
          annotate(yes ? node.subsequent : node.else_clause,env+[condition(node.predicate,!yes)].compact,readers)
        when Prism::OrNode,Prism::AndNode
          annotate(node.left,env,readers)
          annotate(node.right,env+[condition(node.left,Prism::AndNode===node)].compact,readers)
        when Prism::CaseNode
          node.conditions.each do |arm|
            test = nil
            test = Test.new(node.predicate,arm.conditions.first,true) if
              Prism::LocalVariableReadNode===node.predicate && arm.conditions.one? &&
              [Prism::ConstantReadNode,Prism::ConstantPathNode].any? { |k| k===arm.conditions.first }
            annotate(arm.statements,env+[test].compact,readers)
          end
          annotate(node.else_clause,env,readers)
        when Prism::LocalVariableReadNode
          readers[node] = env.reverse.select { |t| t.subject.name==node.name && t.subject.depth.zero? } if node.depth.zero?
        else
          node.compact_child_nodes.each { |c| annotate(c,env,readers) }
        end
      end

      def facts(body)
        @facts ||= {}.compare_by_identity
        @facts[body] ||= begin
          readers = {}.compare_by_identity
          parts = ResponseRoute.nodes(body)
          writes = parts.select { |n| n.type.to_s.match?(/local_variable_.*(write|target)/) }
          unless parts.any? { |n| ExitSlice::UNSTRUCTURED.include?(n.type) }
            annotate(body.body,[],readers)
            direct = Prism::StatementsNode===body.body ? body.body.body : []
            readers.each_value do |tests|
              tests.reject! do |t|
                writes.any? { |w| w.name==t.subject.name &&
                  (w.depth.positive? || !direct.include?(w) || w.location.end_offset>t.subject.location.start_offset) }
              end
            end
          end
          readers
        end
      end

      def local(node,ctx)
        tests = facts(ctx.last)[node]
        return super if !tests || tests.empty?
        events[@current] << :tested
        tests.each do |test|
          next if Symbol===test.condition
          name = resolve_constant(test.condition,ctx.first.first.delete_prefix("::"))
          next unless name && Graph.exact?("::#{name}") && @modules.dig(name,"class")
          next unless lookup(name,true,"===")==["Module",false,0]
          @needs.merge(%i[branch_fact fixed_definitions constant_identity])
          events[@current] << :case
          return ["::#{name}"]
        end
        if tests.any? { |t| t.condition==:truth && !t.positive }
          # Falsey is a property of this edge, independent of any nominal
          # information about the value at entry.
          @needs << :branch_fact
          events[@current] << :falsey
          return ["nil","false"]
        end
        terms = super.flat_map do |term|
          next [term] unless OpaqueResults::Slot===term && @model.seeds.key?(term.id)
          @sources << term.id
          heads(@model.seeds.fetch(term.id))
        end.uniq
        return terms unless terms.all? { |t| String===t && Graph.exact?(t) }
        tests.each do |test|
          before = terms
          case test.condition
          when :truth
            next unless terms.all? { |t| %w[true false bool nil].include?(t) || @modules.dig(t.delete_prefix("::"),"class") }
            terms = terms.flat_map { |t| t=="bool" ? %w[true false] : [t] }
            terms = terms.select { |t| %w[nil false ::NilClass ::FalseClass].include?(t)!=test.positive }
          when :nil_test
            next unless terms.all? do |t|
              klass = {"true"=>"TrueClass","false"=>"FalseClass","nil"=>"NilClass"}.fetch(t,t.delete_prefix("::"))
              hosts = t=="bool" ? %w[TrueClass FalseClass] : @hosts.fetch(klass,[])
              !hosts.empty? && hosts.all? { |h| lookup(h,false,"nil?")==[h=="NilClass" ? "NilClass" : "Kernel",false,0] }
            end
            terms = terms.select { |t| %w[nil ::NilClass].include?(t)==test.positive }
          end
          next if before==terms
          throw :stop,:contradiction if terms.empty?
          events[@current] << test.condition
          @needs << :branch_fact
        end
        terms
      end
    end
    include Transfer
  end
end
