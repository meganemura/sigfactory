# frozen_string_literal: true

require_relative "behavioral_diff"

module VerifiedChanges
  # Syntax eligibility only. A compatible input contract is a separate
  # obligation and a single snapshot supplies no evidence of a change.
  class BehavioralInventory
    def self.field_use(source, name, call)
      body = source.methods_by_name.fetch(name).body
      return :direct_return if body.is_a?(Prism::StatementsNode) && body.body.last.equal?(call)
      parent = body.breadth_first_search { |n| n.compact_child_nodes.include?(call) }
      case parent
      when Prism::CallNode
        return :negation if parent.name == :!
        return :nil_test if parent.name == :nil?
        return :presence if parent.name == :presence
        :receiver
      when Prism::OrNode, Prism::AndNode then "short_circuit_#{parent.right.type}"
      when Prism::IfNode, Prism::UnlessNode then :condition
      when Prism::StatementsNode then :statement
      when Prism::ArgumentsNode then :argument
      else :other
      end
    end

    def self.scan(root, partial: false, rails: false, origins: false)
      if origins
        require_relative "direct_reader"
        graph = ReceiverOrigins.new
        graph.declarations(root)
        graph.index(root)
      end
      columns = []
      direct_kinds = Hash.new(0)
      shared = Hash.new(0)
      guarded_shared = Hash.new(0)
      candidates = Hash.new(0)
      guard_candidates = Hash.new(0)
      counts = Hash.new(0)
      isolated = Hash.new(0)
      calls = Hash.new(0)
      guard_calls = Hash.new(0)
      guard_outcomes = Hash.new(0)
      Dir.glob("{app,lib}/**/*.rb", base: root).sort.each do |path|
        counts[:files] += 1
        text = File.read(File.join(root, path))
        tree = Prism.parse(text)
        raise "parse failure" unless tree.success?
        tree.value.breadth_first_search do |node|
          if node.is_a?(Prism::DefNode)
            isolated[:definitions] += 1
            begin
              # A syntax probe, not a claim about actual owner or dispatch.
              probe = BehavioralDiff.new("class Probe\n#{node.slice}\nend", rails: rails)
              probe.method_expr(node.name)
              isolated[:eligible] += 1
              isolated[:"arity_#{probe.arity(node.name)}"] += 1
            rescue BehavioralDiff::Unknown => e
              isolated[e.message.split(":").first] += 1
            end
          end
          false
        end
        begin
          source = BehavioralDiff.new(text, partial: partial, rails: rails)
        rescue BehavioralDiff::Unknown
          counts[:unsupported_files] += 1
          next
        end
        source.methods_by_name.each_key do |name|
          counts[:methods_in_scope] += 1
          body = source.methods_by_name.fetch(name).body
          guards_only = false
          if body.is_a?(Prism::StatementsNode) && body.body.size > 1
            prefix = body.body[0...-1]
            counts[:sequences] += 1
            counts[:leading_guard] += 1 if BehavioralDiff.guard_return(prefix.first)
            guards_only = prefix.all? { BehavioralDiff.guard_return(_1) }
            counts[:guards_only_prefix] += 1 if guards_only
          end
          begin
            source.method_expr(name)
            counts[:eligible] += 1
            guard_outcomes[:eligible] += 1 if guards_only
            counts[:empty_bodies] += 1 unless source.methods_by_name.fetch(name).body
          rescue BehavioralDiff::Unknown => e
            if e.is_a?(BehavioralDiff::UnknownCall)
              if graph && e.shape.start_with?("implicit/") && e.shape.end_with?("/0")
                matches = graph.origins(source.owner.to_s, false, e.selector)
                category = matches.empty? ? "unresolved" : matches.join("+")
                category = "column/#{graph.column(source.owner.to_s, e.selector).fetch(:kind)}" if matches == [:column]
                if rails && matches == [:column] && DirectReader.new(text, partial: partial).reads?(name, e.selector)
                  column = graph.column(source.owner.to_s, e.selector)
                  direct_kinds[column.fetch(:kind)] += 1
                  columns << column if DirectReader::SUPPORTED.include?(column.fetch(:kind))
                end
                if rails && category == "column/string"
                  outcome = begin
                    probe = SharedReader.new(text, partial: partial)
                    probe.project(name, e.selector)
                    :eligible
                  rescue BehavioralDiff::UnknownCall => failure
                    failure.selector == e.selector ? field_use(probe, name, failure.node) : :another_call
                  rescue BehavioralDiff::Unknown => failure
                    failure.message
                  end
                  shared[outcome] += 1
                  guarded_shared[outcome] += 1 if guards_only
                end
                candidates[category] += 1
                guard_candidates[category] += 1 if guards_only
              end
              calls[e.shape] += 1
              guard_calls[e.shape] += 1 if guards_only
            end
            reason = e.message.start_with?("unsupported expression:") ? e.message : e.message.split(":").first
            counts[reason] += 1
            guard_outcomes[reason] += 1 if guards_only
          end
        end
      end
      { app: File.basename(root), eligible: counts.delete(:eligible) || 0, counts: counts, calls: calls, guard_calls: guard_calls,
        guard_outcomes: guard_outcomes, isolated: isolated,
        direct_kinds: direct_kinds, direct_required: columns.count { _1.fetch(:required) },
        direct_templates: columns.empty? ? 0 : DirectReader.templates(columns),
        shared_string: shared, guarded_string: guarded_shared,
        implicit_candidates: candidates, guard_candidates: guard_candidates }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  origins = !!ARGV.delete("--origins")
  rails = !!ARGV.delete("--rails")
  partial = !!ARGV.delete("--partial")
  abort "Usage: ruby behavioral_inventory.rb [--partial] [--rails] [--origins] APP ..." if ARGV.empty?
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::BehavioralInventory.scan(_1, partial: partial, rails: rails, origins: origins) })
end
