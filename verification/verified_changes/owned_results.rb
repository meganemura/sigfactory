# frozen_string_literal: true

require_relative "gsub_bang"
require_relative "../experiments/method_ast/generated_constructors"

module VerifiedChanges
  # A second pass over the method-result exclusions. Producer classification
  # records conditional core contracts, not a proof of dynamic dispatch.
  class OwnedResults
    WRAPPER = '/(\?-mix:|\(|\))/'
    ENDING = '/[.,;:!]*$/'
    CONTRACTS = { strip: "String#strip", regexpText: "Regexp#to_s", join: "Array#join",
                  slice: "String#[] returning a String", deleteSuffix: "String#delete_suffix",
                  gsub: "String#gsub with replacement" }.freeze

    def initialize
      @constants = Hash.new { |h, k| h[k] = [] }
      @sites = []
    end

    def scan(path, source)
      parsed = Prism.parse(source)
      raise ArgumentError, "cannot parse #{path}" unless parsed.success?
      GeneratedConstructors.walk(parsed.value) do |node, parents|
        case node
        when Prism::ConstantWriteNode
          mod = parents[-2]
          owner = mod.constant_path.slice if mod.is_a?(Prism::ModuleNode) && parents.length == 4
          @constants[node.name] << [owner, node.value.is_a?(Prism::RegularExpressionNode), path,
                                    Digest::SHA256.hexdigest(source)]
        when Prism::CallNode
          next unless node.name == :gsub && GsubBang.exclusion(node, nil) == :method_result_receiver
          @sites << [path, source, node, parents]
        end
      end
    end

    def regexp_definition(receiver, parents)
      return unless receiver.is_a?(Prism::ConstantReadNode)
      definitions = @constants.fetch(receiver.name, [])
      return unless definitions.one?
      mod, literal, path, digest = definitions.first
      klass = parents.grep(Prism::ClassNode).last
      return unless mod && literal && klass&.body.is_a?(Prism::StatementsNode)
      return unless klass.body.body.any? { _1.is_a?(Prism::CallNode) && _1.slice == "include #{mod}" }
      { file: path, sha256: digest, constant: "#{mod}::#{receiver.name}" }
    end

    def producer(call, parents)
      r = call.receiver
      return if r.block || r.safe_navigation? || !r.receiver
      arity = r.arguments&.arguments&.length || 0
      case r.name
      when :strip
        return [:strip] if arity.zero? && r.receiver.is_a?(Prism::CallNode) && r.receiver.name == :to_s
      when :to_s
        evidence = regexp_definition(r.receiver, parents)
        return [:regexpText, evidence] if arity.zero? && evidence
      when :join
        return [:join] if arity == 1 && r.receiver.is_a?(Prism::LocalVariableReadNode)
      when :[]
        return [:slice] if arity == 2 && r.receiver.is_a?(Prism::CallNode) && r.receiver.name == :to_s
      when :delete_suffix
        return [:deleteSuffix] if arity == 1 && r.receiver.is_a?(Prism::CallNode) && r.receiver.name == :delete_prefix
      when :gsub
        return [:gsub] if arity == 2
      end
      nil
    end

    def pattern(call, kind)
      args = call.arguments&.arguments
      return unless args&.size == 2 && args.first.is_a?(Prism::RegularExpressionNode) &&
                    args.last.is_a?(Prism::StringNode) && args.last.unescaped.empty? &&
                    call.call_operator == "." && call.message_loc&.slice == "gsub"
      case [kind, args.first.slice]
      when [:strip, ENDING] then :punctuationEnd
      when [:regexpText, WRAPPER] then :regexpWrapper
      end
    end

    def finish(skipped)
      proofs = []
      counts = Hash.new(0)
      unknown = Hash.new(0)
      rows = []
      @sites.each_with_index do |(path, source, call, parents), id|
        kind, evidence = producer(call, parents)
        unless kind
          unknown[call.receiver.name] += 1
          next
        end
        counts[kind] += 1
        proofs << "def own#{id} := ownership .#{kind} (by decide)\n#print axioms own#{id}"
        pat = pattern(call, kind)
        method = parents.grep(Prism::DefNode).last
        next unless pat && method
        offset = call.message_loc.end_offset
        edited = source.b.insert(offset, "!").force_encoding(source.encoding)
        raise "invalid candidate" unless Prism.parse(edited).success?
        proofs << "def edit#{id} := change (p := .#{kind}) (pat := .#{pat}) (by decide)\n#print axioms edit#{id}"
        rows << { method: method.name, line: call.message_loc.start_line, file: path,
                  sha256: Digest::SHA256.hexdigest(source), edit: { byte_offset: offset, insert: "!" },
                  status: :verified_change, theorem: "Owned.change", scope: :expression_contents,
                  assumes: CONTRACTS.fetch(kind), match: pat, dependency: evidence }.compact
      end
      unless proofs.empty?
        Constructor.verify("import Owned\nopen Owned\n" + proofs.join("\n") + "\n", models: %w[Substitution Owned])
      end
      raise "receiver inventory mismatch" unless skipped[:method_result_receiver] == @sites.length
      skipped.delete(:method_result_receiver)
      skipped[:unresolved_result] = unknown.values.sum unless unknown.empty?
      left = counts.values.sum - rows.size
      skipped[:no_match_proof] = left if left.positive?
      [{ total: @sites.size, conditional_ownership: counts, unresolved: unknown }, rows]
    end
  end
end
