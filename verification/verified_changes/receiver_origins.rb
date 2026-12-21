# frozen_string_literal: true

require_relative "../readers/schema"
require_relative "predicate_inventory"

module VerifiedChanges
  # Diagnostics only. The graph records possible origins, not load order,
  # actual table mappings, or evidence of successful runtime dispatch.
  class ReceiverOrigins < PredicateInventory
    MACROS = %i[attr_reader attr_accessor attribute belongs_to has_one has_many delegate].freeze

    def declarations(root)
      @parents = Hash.new { |h, k| h[k] = [] }
      @macros = Hash.new { |h, k| h[k] = [] }
      @tables = Schema.tables(File.read(File.join(root, "db/schema.rb")))
      Dir.glob("{app,lib}/**/*.rb", base: root).each do |file|
        tree = Prism.parse_file(File.join(root, file))
        raise "parse failure" unless tree.success?
        GeneratedConstructors.walk(tree.value) do |node, parents|
          next unless node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
          owner = GeneratedConstructors.owner(parents + [node])
          next unless owner
          if node.is_a?(Prism::ClassNode) && node.superclass
            @parents[owner] << [:superclass, node.superclass.slice.delete_prefix("::")]
          end
          next unless node.body.is_a?(Prism::StatementsNode)
          node.body.body.each do |stmt|
            next unless stmt.is_a?(Prism::CallNode) && !stmt.receiver
            args = stmt.arguments&.arguments || []
            if %i[include prepend].include?(stmt.name)
              args.each do |arg|
                next unless arg.is_a?(Prism::ConstantReadNode) || arg.is_a?(Prism::ConstantPathNode)
                @parents[owner] << [:module, arg.slice.delete_prefix("::")]
              end
            elsif MACROS.include?(stmt.name)
              args.each do |arg|
                name = Schema.literal(arg)
                @macros[[owner, name]] << stmt.name if name
              end
            end
          end
        end
      end
    end

    def column(owner, name)
      stem = owner.gsub("::", "_").gsub(/([a-z0-9])([A-Z])/, '\1_\2').downcase
      table = stem.end_with?("y") && !stem.match?(/[aeiou]y$/) ? "#{stem.chop}ies" : "#{stem}s"
      @tables.dig(table, name.to_s)
    end

    def origins(owner, singleton, name)
      found = []
      found << :column if !singleton && column(owner, name)
      seen = {}
      queue = [[nil, owner]]
      until queue.empty?
        edge, current = queue.shift
        next if seen[current]
        seen[current] = true
        found << edge if edge && @index.key?([current, singleton, name])
        found << :macro if !singleton && @macros[[current, name.to_s]].any?
        @parents[current].each do |kind, parent|
          next if singleton && kind == :module
          queue << [kind, parent]
        end
      end
      found.uniq.sort
    end

    def receiver_gap(call)
      gap = super
      return gap unless gap == :missing_definition
      owner, singleton = @current.key
      if call.receiver && !call.receiver.is_a?(Prism::SelfNode)
        owner = call.receiver.slice.delete_prefix("::")
        singleton = true
      end
      matches = origins(owner, singleton, call.name)
      @origins[matches.empty? ? "unresolved" : matches.join("+")] += 1
      gap
    end

    def check(root)
      declarations(root)
      @origins = Hash.new(0)
      result = super
      raise "origin accounting mismatch" unless @origins.values.sum == result[:inner_calls][:missing_definition]
      result.merge(candidate_origins: @origins)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby receiver_origins.rb APP ..." if ARGV.empty?
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::ReceiverOrigins.new.check(_1) })
end
