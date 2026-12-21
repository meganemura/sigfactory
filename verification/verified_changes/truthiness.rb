# frozen_string_literal: true

require_relative "nil_guards"

module VerifiedChanges
  class Truthiness < NilGuards
    FLOW = "../../contracts/gems/activerecord/flow/Flow"
    # Relation preservation is an explicit premise for these scope chains.
    SCOPES = %i[where order active without_bots].freeze

    def models(root)
      bases = {}
      Dir.glob("app/models/**/*.rb", base: root).each do |file|
        GeneratedConstructors.walk(Prism.parse_file(File.join(root, file)).value) do |node, parents|
          next unless node.is_a?(Prism::ClassNode) && node.superclass
          bases[GeneratedConstructors.owner(parents + [node])] = node.superclass.slice.delete_prefix("::")
        end
      end
      bases.select { |_, base| base == "ActiveRecord::Base" ||
        (base == "ApplicationRecord" && bases[base] == "ActiveRecord::Base") }.keys.compact.sort
    end

    def finder(rhs)
      return unless rhs.is_a?(Prism::CallNode) && rhs.name == :find_by && !rhs.safe_navigation? && !rhs.block
      receiver = rhs.receiver
      scopes = []
      while receiver.is_a?(Prism::CallNode) && SCOPES.include?(receiver.name) &&
            !receiver.safe_navigation? && !receiver.block && receiver.receiver
        scopes.unshift(receiver.name)
        receiver = receiver.receiver
      end
      model = case receiver
              when Prism::ConstantReadNode, Prism::ConstantPathNode
                receiver.slice.delete_prefix("::")
              when nil, Prism::SelfNode
                @current.key.first if @current.key[1]
              end
      return unless @models.include?(model) && !@index.key?([model, true, :find_by])
      { model: model, model_id: @models.index(model), scopes: scopes, line: rhs.location.start_line }
    end

    def origin(method, node, parents)
      return finder(node.value) if node.is_a?(Prism::LocalVariableWriteNode)
      outer = parents[1]
      return unless outer && parents.first.equal?(method.body)
      return if writes(outer).include?(node.name)
      stmt = method.body.body.take_while { !_1.equal?(outer) }.reverse.find { writes(_1).include?(node.name) }
      finder(stmt.value) if stmt.is_a?(Prism::LocalVariableWriteNode) && stmt.name == node.name
    end

    def guard(path, method, node, parents, code)
      chain = parents.dup
      expr = node
      while chain.last.is_a?(Prism::StatementsNode) && chain.last.body.one? &&
            chain[-2].is_a?(Prism::ParenthesesNode)
        chain.pop
        expr = chain.pop
      end
      inverted = chain.last.is_a?(Prism::CallNode) && chain.last.name == :! && chain.last.receiver.equal?(expr)
      expr = chain.pop if inverted
      op = chain.last
      return unless ((op.is_a?(Prism::IfNode) || op.is_a?(Prism::UnlessNode)) && op.predicate.equal?(expr)) ||
                    op.is_a?(Prism::AndNode) || op.is_a?(Prism::OrNode)
      # The final operand is only tested if its enclosing expression is.
      if op.respond_to?(:right) && op.right.equal?(expr)
        parent = chain[-2]
        return unless parent.is_a?(Prism::AndNode) || parent.is_a?(Prism::OrNode) ||
                      (parent.respond_to?(:predicate) && parent.predicate.equal?(op))
      end
      row = { truth: true, file: path, method: method.name, local: node.name,
              line: node.location.start_line, reads: [], outcome: :unsupported }
      @truth << row
      return unless @current && node.depth.zero? && parents.none? { boundary?(_1) }
      row[:outcome] = :no_live_read
      row[:finder] = origin(method, node, parents)
      route(row, expr, chain, !inverted, code)
    end

    def emit(row, required, taken, changes, code)
      return super unless row[:truth]
      path = "⟨#{!required}, #{taken}, 0, [#{Array.new(changes.size, 1).join(', ')}]⟩"
      term = "live"
      row[:outcome] = :truthy
      if row[:finder]
        term = "finder #{row[:finder][:model_id]}"
        row[:outcome] = :record
      end
      code << "def truth#{@truth.size}_#{row[:reads].size} := Truthiness.#{term} #{path} (by decide)\n"
    end

    def offsets(rows)
      rows.flat_map { |row| row[:reads].map { |r| [row[:file], r[:offset]] } }.uniq
    end

    def check(root)
      @models = models(root)
      @truth = []
      base = super do |code, defs|
        code.prepend("import Truthiness\n")
        eligible = defs.to_h { [_1.node, _1] }
        @inventory.each do |path, method|
          next unless method.body
          @current = eligible[method]
          GeneratedConstructors.walk(method.body) do |node, parents|
            next unless node.is_a?(Prism::LocalVariableReadNode) || node.is_a?(Prism::LocalVariableWriteNode)
            next if parents.any? { _1.is_a?(Prism::DefNode) }
            guard(path, method, node, parents, code)
          end
        end
        [FLOW, "Truthiness"]
      end
      old = offsets(base[:details])
      fresh = offsets(@truth)
      { app: base[:app], methods: base[:methods], previous: old.size, guards: @truth.size,
        outcomes: @truth.map { _1[:outcome] }.tally, reads: fresh.size,
        added: (fresh - old).size, combined: (fresh | old).size,
        record_reads: offsets(@truth.select { _1[:outcome] == :record }).size,
        requires: "ordinary Ruby negation, no hidden writes, indexed model and scope dispatch, normal Active Record find_by",
        details: @truth }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby truthiness.rb APP ..." if ARGV.empty?
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::Truthiness.new.check(_1) })
end
