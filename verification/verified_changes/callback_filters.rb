# frozen_string_literal: true

require_relative "callback_root"

module VerifiedChanges
  class CallbackFilters < CallbackRoot
    ROOTS = %w[ActionController::Base ActionController::API].freeze
    OPS = %i[before_action prepend_before_action skip_before_action].freeze

    def self.rule(call)
      args = (call.arguments&.arguments || []).dup
      name = args.shift
      return unless OPS.include?(call.name) && !call.receiver && !call.block && name.is_a?(Prism::SymbolNode)
      return [name.unescaped, [:all, []]] if args.empty?
      opts = args.first
      return unless args.one? && opts.is_a?(Prism::KeywordHashNode) && opts.elements.one?
      pair = opts.elements.first
      return unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode)
      key = pair.key.unescaped
      return unless %w[only except].include?(key)
      values = pair.value.is_a?(Prism::ArrayNode) ? pair.value.elements : [pair.value]
      return unless values.any? && values.all? { _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }
      [name.unescaped, [key.to_sym, values.map(&:unescaped)]]
    end

    # Top-level classes only. This is the visible declaration list.
    def self.chain(index, owner, seen = [], &expand)
      return [] if ROOTS.include?(owner)
      definitions = index.fetch(owner, [])
      raise Unknown, "ambiguous ancestry" unless definitions.one? && !seen.include?(owner)
      klass = definitions.first
      parent = klass.superclass&.slice
      raise Unknown, "unknown parent" unless parent
      hooks = chain(index, parent, seen + [owner], &expand)
      body = klass.body
      return hooks unless body
      raise Unknown, "unsupported body" unless body.is_a?(Prism::StatementsNode)
      declarations = expand ? expand.call(body.body) : body.body
      declarations.each do |call|
        next if call.is_a?(Prism::DefNode)
        unless call.is_a?(Prism::CallNode) && OPS.include?(call.name)
          nested = call.breadth_first_search do |n|
            n.is_a?(Prism::CallNode) && (OPS.include?(n.name) ||
              %i[include prepend around_action prepend_around_action skip_action_callback set_callback
                 skip_callback append_before_action reset_callbacks].include?(n.name))
          end
          raise Unknown, "unmodeled registration (#{nested.name})" if nested
          next
        end
        name, filter = rule(call)
        raise Unknown, "dynamic filter" unless name
        prior = hooks.find { _1.first == name }
        if call.name == :skip_before_action
          raise Unknown, "unmatched or repeated skip" unless prior && !prior.last
          prior[2] = filter
        else
          raise Unknown, "repeated registration" if prior
          row = [name, filter, nil]
          call.name == :prepend_before_action ? hooks.unshift(row) : hooks.push(row)
        end
      end
      hooks
    end

    def self.selected?(filter, action)
      kind, values = filter
      kind == :all || (values.include?(action) == (kind == :only))
    end

    def self.check(hooks, action, effects)
      ids = { action.to_s => 0 }
      encode = lambda do |filter|
        kind, values = filter
        raise Unknown unless %i[only except all].include?(kind)
        next ".all" if kind == :all
        "(.#{kind} [#{values.map { |v| ids[v] ||= ids.size }.join(', ')}])"
      end
      expected = []
      mask = []
      terms = hooks.map do |name, filter, skip|
        effect = effects.fetch(name) { raise Unknown, "missing reviewed effect" }
        raise Unknown unless %i[keep set clear halt].include?(effect)
        mask << (selected?(filter, action.to_s) && !(skip && selected?(skip, action.to_s)))
        if mask.last
          expected << effect
        end
        "⟨#{encode.call(filter)}, #{skip ? "(some #{encode.call(skip)})" : 'none'}, .#{effect}⟩"
      end
      verdict = verify_steps(expected)
      Constructor.verify(<<~LEAN, models: %w[CallbackRoot CallbackFilter])
        import CallbackFilter
        open CallbackFilter CallbackRoot
        def hooks : List Hook := [#{terms.join(', ')}]
        example : hooks.map (active 0) = [#{mask.join(", ")}] := by decide
        example : initialized (plan 0 hooks) = #{verdict == :initialized} := by decide
        example : (run (plan 0 hooks) false).isEmpty = #{verdict == :unreachable} := by decide
        def result := exactAction 0 hooks
      LEAN
      verdict
    end

    def self.scan_filters(root)
      index = Hash.new { |h,k| h[k] = [] }
      Dir.glob("app/controllers/**/*.rb", base: root).each do |file|
        tree = Prism.parse_file(File.join(root, file))
        raise Unknown unless tree.success?
        tree.value.statements.body.grep(Prism::ClassNode).each { |c| index[c.constant_path.slice] << c }
      end
      counts = Hash.new(0)
      index.each_key do |owner|
        hooks = chain(index, owner)
        counts[:resolved] += 1
        counts[:with_hooks] += 1 if hooks.any?
      rescue Unknown => e
        counts[e.message] += 1
      end
      { app: File.basename(root), top_level_names: index.size, counts: counts }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::CallbackFilters.scan_filters(_1) })
end
