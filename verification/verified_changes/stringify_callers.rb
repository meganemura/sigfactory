# frozen_string_literal: true

require_relative "stringify_delta"

module VerifiedChanges
  class StringifyCallers < StringifyDelta
    OPS = { nil?: :isNil, present?: :present, blank?: :blank, to_s: :convert, :! => :negate }.freeze

    def self.observation(call, parent, method)
      return :unknown if call.arguments || call.safe_navigation? || call.block
      if parent.is_a?(Prism::CallNode) && parent.receiver.equal?(call) &&
         !parent.arguments && !parent.block && !parent.safe_navigation?
        return OPS.fetch(parent.name, :other_send)
      end
      if [Prism::IfNode, Prism::UnlessNode].any? { parent.is_a?(_1) } && parent.predicate.equal?(call)
        return :truth
      end
      return :value if parent.equal?(method.body) && parent.body.last.equal?(call)
      :unknown
    end

    def self.keyword?(call, parents, method)
      hash, pair = parents.last(2)
      return false unless hash.is_a?(Prism::KeywordHashNode) && pair.is_a?(Prism::AssocNode) &&
                          pair.value.equal?(call) && !call.arguments && !call.block && !call.safe_navigation?
      keys = hash.elements.map do |elem|
        return false unless elem.is_a?(Prism::AssocNode) && elem.key.is_a?(Prism::SymbolNode)
        elem.key.unescaped
      end
      receiver = call.receiver
      keys.uniq.size == keys.size && receiver.is_a?(Prism::LocalVariableReadNode) && receiver.depth.zero? &&
        method&.parameters&.requireds&.any? { |p| p.is_a?(Prism::RequiredParameterNode) && p.name == receiver.name }
    end

    def self.verify(observers)
      code = +"import StringifyCaller\nopen StringifyCaller StringifyDelta\n"
      results = observers.map.with_index do |(op, required), i|
        raise Unknown, "unsupported observation" unless (OPS.values + %i[value truth keyword]).include?(op)
        same = required || %i[blank present convert].include?(op)
        code << <<~LEAN
          theorem site#{i} (blank : Text → Bool) (law : blank none = blank (some "")) :
              (∀ c x, Columns.conforms (Columns.compile ⟨.string, some #{!required}⟩) c →
                Columns.read c = some x → observe blank .#{op} (stringify x) = observe blank .#{op} x) ↔
                #{same ? "True" : "False"} :=
            (stable blank law .#{op} #{required}).trans (by decide)
        LEAN
        same ? :stable : :nil_witness
      end
      Constructor.verify(code, models: ReaderContracts::MODELS + %w[StringifyDelta StringifyCaller]) unless observers.empty?
      results.tally
    end

    def self.scan(root)
      targets = {}
      owners = {}
      each_transform(root) do |column, node, file, source, name|
        next unless candidate(column, node)
        targets[[file, name]] = column.fetch(:required)
        owners[[file, name]] = source.owner
      end
      counts = Hash.new(0)
      observers = []
      callers = {}
      hypotheses = []
      keyword_methods = {}
      by_name = targets.keys.group_by(&:last)
      Dir.glob("{app,lib}/**/*.rb", base: root).each do |file|
        tree = Prism.parse_file(File.join(root, file)).value
        GeneratedConstructors.walk(tree) do |call, parents|
          next unless call.is_a?(Prism::CallNode) && by_name.key?(call.name)
          method = parents.reverse.find { _1.is_a?(Prism::DefNode) }
          if !targets.key?([file, call.name]) || (call.receiver && !call.receiver.is_a?(Prism::SelfNode))
            counts[:name_only] += 1
            if by_name.fetch(call.name).one? && keyword?(call, parents, method)
              target = by_name.fetch(call.name).first
              required = targets.fetch(target)
              hypotheses << [:keyword, required]
              yield method, call, parents, owners.fetch(target), required if block_given?
              keyword_methods[[file, method.location.start_offset]] = true
            end
            next
          end
          top = tree.statements.body
          owner = top.find { |n| n.is_a?(Prism::ClassNode) || n.is_a?(Prism::ModuleNode) }
          if !method || method.receiver || !owner.body.body.include?(method) ||
             parents.any? { _1.is_a?(Prism::BlockNode) || _1.is_a?(Prism::LambdaNode) }
            counts[:unknown_scope] += 1
            next
          end
          op = observation(call, parents.last, method)
          counts[op] += 1
          callers[[file, method.location.start_offset]] = true
          observers << [op, targets.fetch([file, call.name])] unless %i[unknown other_send].include?(op)
        end
      end
      { app: File.basename(root), targets: targets.size, sites: counts, local_callers: callers.size, local_templates: verify(observers),
        unconfirmed_keyword_methods: keyword_methods.size, unconfirmed_keyword_sites: verify(hypotheses) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::StringifyCallers.scan(_1) })
end
