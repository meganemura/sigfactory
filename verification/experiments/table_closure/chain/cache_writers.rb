# frozen_string_literal: true

require_relative "cached_receivers"

module Chain
  class CacheWriters < AllocationPool
    FIELDS = %i[@errors @_params].freeze
    attr_reader :writes

    def initialize
      super
      @writes = Hash.new { |h,k| h[k] = Set.new }
    end

    def visit(tree)
      scan = Source.new
      scan.scan(tree)
      scan.defs.each do |(owner,eigen,method),nodes|
        next if eigen
        nodes.each do |node|
          shape = CachedReceivers.shape(node)
          ResponseRoute.nodes(node).each do |part|
            if part.is_a?(Prism::CallNode) && %i[instance_variable_set remove_instance_variable].include?(part.name)
              arg = part.arguments&.arguments&.first
              FIELDS.each do |field|
                next if arg.respond_to?(:unescaped) && arg.unescaped != field.to_s
                writes[[owner,field]] << :reflective
              end
            end
            next unless part.type.to_s.start_with?("instance_variable_") && !part.is_a?(Prism::InstanceVariableReadNode)
            next unless FIELDS.include?(part.name)
            kind = if part.is_a?(Prism::InstanceVariableWriteNode) && part.value.is_a?(Prism::NilNode)
                     :reset
                   elsif shape && part.equal?(node.body.body.first) &&
                         CachedReceivers::READERS[[owner,false,method]]&.last&.split("::")&.last == shape.last
                     :allocation
                   else
                     :other
                   end
            writes[[owner,part.name]] << kind
          end
        end
      end
    end

    def classify(id,field,modules)
      return :caller_needed unless id.start_with?("m:::","v:::") && !id.include?(".")
      name = id[4..].split(/[#@]/).first
      ancestors = modules.dig(name,"objects")
      return :unindexed unless ancestors
      kinds = ancestors.flat_map { |a| writes.fetch(["::#{a}",field],[]).to_a }.to_set
      return :reflective if kinds.include?(:reflective)
      return :other if kinds.include?(:other)
      kinds.include?(:allocation) ? :allocation_or_reset : :unindexed
    end

    def self.groups(root,project,run)
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      scan = new
      scan.visit(Prism.parse(Input.read(root)).value)
      p application: scan.writes.values.flat_map(&:to_a).tally
      scan.read_gems(project,modules)
      run[5].flat_map do |id,requests|
        requests.filter_map do |request|
          next unless request.first&.start_with?("external:")
          owner = JSON.parse(request.first.delete_prefix("external:")).first
          field = CachedReceivers::READERS[owner]&.first
          [field,scan.classify(id,field.to_sym,modules)] if field
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  groups = pairs.map.with_index { |pair,i| Chain::CacheWriters.groups(*pair,runs[i]) }
  p groups.flatten(1).tally
end
