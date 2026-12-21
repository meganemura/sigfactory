# frozen_string_literal: true

require_relative "callback_filters"

module VerifiedChanges
  class CallbackIncludes < CallbackFilters
    def self.project(mod)
      body = mod.body
      return [] unless body
      raise Unknown, "module body" unless body.is_a?(Prism::StatementsNode)
      concern = false
      registrations = nil
      body.body.each do |stmt|
        next if stmt.is_a?(Prism::DefNode) && !stmt.receiver
        if stmt.is_a?(Prism::ConstantWriteNode)
          next if %i[string_node symbol_node integer_node true_node false_node nil_node].include?(stmt.value.type)
          raise Unknown, "constant expression #{stmt.value.type}"
        end
        raise Unknown, "module statement #{stmt.type}" unless stmt.is_a?(Prism::CallNode) && !stmt.receiver
        case stmt.name
        when :private, :protected, :public
          raise Unknown, "visibility arguments" if stmt.arguments || stmt.block
        when :extend
          unless !concern && !stmt.block && stmt.arguments&.arguments&.map(&:slice) == ["ActiveSupport::Concern"]
            raise Unknown, "other extension"
          end
          concern = true
        when :included
          block = stmt.block
          unless concern && !registrations && !stmt.arguments && block.is_a?(Prism::BlockNode) &&
                 !block.parameters && block.body.is_a?(Prism::StatementsNode)
            raise Unknown, "dynamic included block"
          end
          registrations = block.body.body
          unless registrations.all? { |c| c.is_a?(Prism::CallNode) && rule(c) }
            yield block, registrations if block_given?
            raise Unknown, "unsupported included declarations"
          end
        else
          raise Unknown, "other module macro"
        end
      end
      registrations || []
    end

    def self.expand_chain(classes, modules, owner, events, first: nil)
      included = {}
      groups = []
      hooks = chain(classes, owner) do |body|
        body.flat_map do |call|
          next [call] unless call.is_a?(Prism::CallNode) && call.name == :include
          args = call.arguments&.arguments
          unless !call.receiver && !call.block && args&.any? &&
                 args.all? { _1.slice.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/) }
            raise Unknown, "dynamic include"
          end
          groups << args.map(&:slice)
          groups.last.reverse.flat_map do |key|
            definitions = modules.fetch(key, [])
            if first && first.empty?
              local = definitions.one? && definitions.first.body
              concern = local.is_a?(Prism::StatementsNode) && local.body.any? { |s| s.is_a?(Prism::CallNode) && s.name == :extend && s.arguments&.arguments&.first&.slice == "ActiveSupport::Concern" }
              first << (definitions.one? ? (concern ? :concern : :ordinary) : :unresolved)
            end
            raise Unknown, "missing or ambiguous module" unless definitions.one?
            events << key
            next [] if included[key]
            included[key] = true
            project(definitions.first) { |block, stmts| yield block, stmts if block_given? }
          end
        end
      end
      verify_order(groups, included.keys) if groups.any?
      hooks
    end

    def self.verify_order(groups, ordered)
      ids = groups.flatten.uniq.each_with_index.to_h
      input = groups.map { |g| g.map { ids.fetch(_1) } }
      output = ordered.map { ids.fetch(_1) }
      Constructor.verify(<<~LEAN, models: ["CallbackInclude"])
        import CallbackInclude
        open CallbackInclude
        example : order #{input.inspect} = #{output.inspect} := by decide
      LEAN
    end

    def self.inventory_includes(root)
      nodes = Dir.glob("app/controllers/**/*.rb", base: root).flat_map do |file|
        tree = Prism.parse_file(File.join(root, file))
        raise Unknown unless tree.success?
        tree.value.statements.body
      end
      modules = nodes.grep(Prism::ModuleNode).group_by { _1.constant_path.slice }
      classes = nodes.grep(Prism::ClassNode).group_by { _1.constant_path.slice }
      counts = Hash.new(0)
      first_seen = []
      classes.each_key do |owner|
        events = []
        first = []
        first_seen << first
        expand_chain(classes, modules, owner, events, first: first) { |block, stmts| yield block, stmts if block_given? }
        counts[events.empty? ? :unchanged : :expanded] += 1
      rescue Unknown => e
        counts[e.message] += 1
      end
      { app: File.basename(root), counts: counts, first_module: first_seen.flatten.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::CallbackIncludes.inventory_includes(_1) })
end
