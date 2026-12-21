# frozen_string_literal: true

require_relative "method_inputs"

module VerifiedChanges
  # Counterfactuals only. Never issue a certificate from a hypothetical rule.
  class ReturnGaps < MethodInputs
    RULES = %i[text literal interpolation boolean integer array hash symbol nil
               to_s comparison present redirect_to].freeze

    def initialize
      super(rules: [])
    end

    def result_type(_fact)
      :hypothetical
    end

    def producer_fact(node, prior)
      return super unless @rule
      return super if @string && target(node)
      hit = case @rule
            when :text then node.is_a?(Prism::StringNode) || node.is_a?(Prism::InterpolatedStringNode)
            when :literal then node.is_a?(Prism::StringNode)
            when :interpolation then node.is_a?(Prism::InterpolatedStringNode)
            when :boolean then node.is_a?(Prism::TrueNode) || node.is_a?(Prism::FalseNode)
            when :integer then node.is_a?(Prism::IntegerNode)
            when :array then node.is_a?(Prism::ArrayNode)
            when :hash then node.is_a?(Prism::HashNode)
            when :symbol then node.is_a?(Prism::SymbolNode)
            when :nil then node.is_a?(Prism::NilNode)
            else
              selectors = { to_s: [:to_s], comparison: [:==], present: [:present?], redirect_to: [:redirect_to] }
              node.is_a?(Prism::CallNode) && !node.safe_navigation? && selectors.fetch(@rule).include?(node.name)
            end
      return Fact.new("hypothesis", true, []) if hit
      @string || target(node) ? super : ENTRY
    end

    def closure(defs, rule)
      @rule = rule
      @string = [nil, :text, :literal, :interpolation, :to_s].include?(rule)
      @proofs.clear
      loop do
        count = @proofs.size
        defs.each do |d|
          @proofs[d.key] = d if !@proofs.key?(d.key) && analyze(d).known
        end
        break if count == @proofs.size
      end
      @proofs.keys
    end

    def reason(d, node)
      return :unsupported_owner unless d
      return :duplicate_definition unless @index[d.key].one?
      return :empty_body unless node.body
      return :rescue_or_ensure unless node.body.is_a?(Prism::StatementsNode)
      return :captured_or_reflective_write if unsafe_scope?(node)
      tail = node.body.body.last
      explicit = tail.is_a?(Prism::ReturnNode) && tail.arguments&.arguments&.one?
      return :early_exit if node.body.breadth_first_search do |n|
        n.is_a?(Prism::BreakNode) || (n.is_a?(Prism::ReturnNode) && !(explicit && n.equal?(tail)))
      end
      tail = tail.arguments.arguments.first if explicit
      case tail
      when Prism::IfNode, Prism::UnlessNode, Prism::CaseNode then :unresolved_branch
      when Prism::CallNode
        return :safe_navigation if tail.safe_navigation?
        return :redirect_preconditions if tail.name == :redirect_to
        return :unresolved_call
      when Prism::StringNode, Prism::InterpolatedStringNode then :text
      when Prism::ArrayNode, Prism::HashNode, Prism::TrueNode, Prism::FalseNode,
           Prism::IntegerNode, Prism::SymbolNode, Prism::NilNode then :other_literal
      when Prism::AndNode, Prism::OrNode then :short_circuit
      else tail.type
      end
    end

    def inventory(root, control: false, union: false, boolean: false)
      @index.clear
      defs = index(root)
      raise ArgumentError, "select one comparison" if [control, union, boolean].count(true) > 1
      rules = control ? %i[redirect text] : []
      rules = %i[redirect text control] if union
      rules = %i[redirect text control union fallback] if boolean
      baseline = MethodInputs.new(rules: rules).report(root)
      if control || union || boolean
        old = baseline[:summaries].map { _1[:key] }
        gains = {}
      else
        old = closure(defs, nil)
        gains = RULES.to_h { |rule| [rule, (closure(defs, rule) - old).size] }
      end
      enabled = %i[redirect text control]
      enabled = rules + [:union] if union
      enabled = rules + [:boolean] if boolean
      current = MethodInputs.new(rules: enabled).report(root)
      raise "baseline drift" unless baseline[:summaries].map { _1[:key] }.sort_by(&:inspect) == old.sort_by(&:inspect)
      by_node = @index.values.flatten.to_h { [_1.node, _1] }
      types = current[:summaries].to_h { [_1[:key], _1[:type]] }
      raise "lost or changed proof" unless baseline[:summaries].all? { types[_1[:key]] == _1[:type] }
      rows = @inventory.map do |file, node|
        d = by_node[node]
        why = reason(d, node)
        { file: file, line: node.location.start_line, offset: node.location.start_offset,
          name: node.name, before: old.include?(d&.key) ? :proved : (!control && !union && !boolean && why == :redirect_preconditions ? :redirect_to : why),
          after: types.key?(d&.key) ? :proved : why, type: types[d&.key],
          selector: (node.body.body.last.name if why == :unresolved_call &&
                     node.body.body.last.is_a?(Prism::CallNode)) }
      end
      raise "incomplete accounting" unless rows.count { _1[:type] } == current[:methods]
      { app: File.basename(File.expand_path(root)), definitions: rows.size,
        before: rows.map { _1[:before] }.tally, after: rows.map { _1[:after] }.tally,
        types: types.values.tally, nullable_uses: current[:nullable_uses], hypothetical_gains: gains, requires: current[:requires], rows: rows }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  control = !!ARGV.delete("--control")
  union = !!ARGV.delete("--union")
  boolean = !!ARGV.delete("--boolean")
  abort "Usage: ruby return_gaps.rb [--control|--union|--boolean] APP ..." if ARGV.empty?
  reports = ARGV.map { VerifiedChanges::ReturnGaps.new.inventory(_1, control: control, union: union, boolean: boolean) }
  totals = %i[before after types hypothetical_gains].to_h do |field|
    counts = Hash.new(0)
    reports.each { |r| r[field].each { |k, n| counts[k] += n } }
    [field, counts.sort_by { |_, n| -n }.to_h]
  end
  puts JSON.pretty_generate(totals: totals, apps: reports)
end
